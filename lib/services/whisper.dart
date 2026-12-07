import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../l10n/tr.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

/// The strong speech recognition that runs inside the phone with no internet: OpenAI's Whisper
/// (MIT licence), as prepared for sherpa-onnx. It is not inside the app: it is downloaded once,
/// when he chooses it, straight from where it is published (Hugging Face), and kept on the phone.
class Whisper {
  Whisper._();
  static final Whisper I = Whisper._();

  static const _hf = 'https://huggingface.co/csukuangfj';

  /// A copy of the same files kept in the app's own repository, used when the first place cannot be reached.
  static const _gh = 'https://github.com/www774475437-svg/smart-ledger/releases/download/whisper-models';
  static String _backup(String url) => '$_gh/${url.split('/').last}';

  /// «small» hears Arabic best; «base» is lighter and quicker on older phones.
  /// file -> [address, smallest size of a complete download]
  static const models = <String, Map<String, List<Object>>>{
    'small': {
      'encoder.int8.onnx': ['$_hf/sherpa-onnx-whisper-small/resolve/main/small-encoder.int8.onnx', 100000000],
      'decoder.int8.onnx': ['$_hf/sherpa-onnx-whisper-small/resolve/main/small-decoder.int8.onnx', 240000000],
      'tokens.txt': ['$_hf/sherpa-onnx-whisper-small/resolve/main/small-tokens.txt', 500000],
    },
    'base': {
      'encoder.int8.onnx': ['$_hf/sherpa-onnx-whisper-base/resolve/main/base-encoder.int8.onnx', 20000000],
      'decoder.int8.onnx': ['$_hf/sherpa-onnx-whisper-base/resolve/main/base-decoder.int8.onnx', 100000000],
      'tokens.txt': ['$_hf/sherpa-onnx-whisper-base/resolve/main/base-tokens.txt', 500000],
    },
  };
  static const sizeMb = {'small': 375, 'base': 160};

  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<String> _dir(String k) async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/whisper_$k');
    if (!await d.exists()) await d.create(recursive: true);
    return d.path;
  }

  /// The model he downloaded, if any (the strong one first).
  Future<String?> installedKind() async {
    for (final k in ['small', 'base']) {
      if (await installed(k)) return k;
    }
    return null;
  }

  Future<bool> installed(String k) async {
    if (!supported) return false;
    try {
      final d = await _dir(k);
      for (final e in models[k]!.entries) {
        final f = File('$d/${e.key}');
        if (!await f.exists() || await f.length() < (e.value[1] as int)) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _cancel = false;
  void cancel() => _cancel = true;

  /// Downloads a model; [onProgress] gets 0..1. Throws when it fails or is cancelled.
  Future<void> download(String k, void Function(double) onProgress) async {
    _cancel = false;
    final d = await _dir(k);
    final total = sizeMb[k]! * 1000000;
    var done = 0;
    final client = http.Client();
    try {
      for (final e in models[k]!.entries) {
        final need = e.value[1] as int;
        final f = File('$d/${e.key}');
        if (await f.exists() && await f.length() >= need) {
          done += await f.length();
          onProgress((done / total).clamp(0.0, 1.0));
          continue;
        }
        final tmp = File('${f.path}.part');
        final url = e.value[0] as String;
        var r = await client.send(http.Request('GET', Uri.parse(url))).timeout(const Duration(seconds: 30), onTimeout: () => throw Exception('timeout'));
        if (r.statusCode != 200) {
          // the first place failed: the copy in the app's own GitHub
          r = await client.send(http.Request('GET', Uri.parse(_backup(url))));
        }
        if (r.statusCode != 200) throw Exception('http ${r.statusCode}');
        final sink = tmp.openWrite();
        var last = 0;
        try {
          await for (final chunk in r.stream) {
            if (_cancel) throw Exception('cancelled');
            sink.add(chunk);
            done += chunk.length;
            if (done - last > 500000) {
              last = done;
              onProgress((done / total).clamp(0.0, 1.0));
            }
          }
        } finally {
          await sink.close();
        }
        if (await tmp.length() < need) throw Exception('short file');
        await tmp.rename(f.path);
      }
      onProgress(1);
    } finally {
      client.close();
    }
  }

  Future<void> remove(String k) async {
    try {
      await Directory(await _dir(k)).delete(recursive: true);
    } catch (_) {}
  }

  // ───────────── one sentence: record, then write it down ─────────────

  final AudioRecorder _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _mic;
  final BytesBuilder _buf = BytesBuilder(copy: false);
  bool recording = false;

  /// Opens the microphone. Returns a message when it cannot.
  Future<String?> start() async {
    if (!await _rec.hasPermission()) return tr('اسمح للتطبيق باستخدام الميكروفون من إعدادات الجوال');
    _buf.clear();
    try {
      final s = await _rec.startStream(const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: 16000, numChannels: 1));
      _mic = s.listen(_buf.add);
      recording = true;
      return null;
    } catch (_) {
      return tr('تعذّر فتح الميكروفون');
    }
  }

  /// Closes the microphone and writes down what was said (in its own thread, so the screen never freezes).
  Future<String> stopAndWrite(String kind) async {
    recording = false;
    await _mic?.cancel();
    _mic = null;
    try {
      await _rec.stop();
    } catch (_) {}
    final bytes = _buf.takeBytes();
    if (bytes.length < 16000) return '';
    final dir = await _dir(kind);
    return Isolate.run(() => _write(dir, bytes));
  }
}

String _write(String dir, Uint8List bytes) {
  so.initBindings();
  final rec = so.OfflineRecognizer(so.OfflineRecognizerConfig(
    model: so.OfflineModelConfig(
      whisper: so.OfflineWhisperModelConfig(encoder: '$dir/encoder.int8.onnx', decoder: '$dir/decoder.int8.onnx', language: 'ar', task: 'transcribe'),
      tokens: '$dir/tokens.txt',
      modelType: 'whisper',
      numThreads: 4,
      debug: false,
    ),
  ));
  final n = bytes.length ~/ 2;
  final bd = ByteData.sublistView(bytes);
  final f = Float32List(n);
  for (var i = 0; i < n; i++) {
    f[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
  }
  // Whisper hears at most 30 seconds at a time
  final st = rec.createStream();
  st.acceptWaveform(samples: n > 480000 ? Float32List.sublistView(f, 0, 480000) : f, sampleRate: 16000);
  rec.decode(st);
  final text = rec.getResult(st).text.trim();
  st.free();
  rec.free();
  return text;
}
