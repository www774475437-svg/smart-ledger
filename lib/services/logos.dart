import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as im;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/pay_data.dart';

/// The pictures the developer put for banks and wallets, from his panel. They are kept in one
/// record, read again only when its number changes, so everyone sees a new picture with no new app.
/// A bank with no picture keeps its letters.
class Logos extends ChangeNotifier {
  Logos._();
  static final Logos I = Logos._();
  final Map<String, String> _b64 = {};
  final Map<String, Uint8List> _bytes = {};
  int version = 0;

  /// One name for a bank whichever language it is shown in.
  static String keyOf(String name) {
    final n = name.trim();
    for (final c in kPayCountries) {
      for (final w in c.ways) {
        if (w.$1 == n || w.$2 == n) return w.$2.toLowerCase();
      }
    }
    return n.toLowerCase();
  }

  Uint8List? of(String name) {
    final k = keyOf(name);
    final b = _bytes[k];
    if (b != null) return b;
    final s = _b64[k];
    if (s == null) return null;
    try {
      return _bytes[k] = base64Decode(s);
    } catch (_) {
      return null;
    }
  }

  String? b64Of(String name) => _b64[keyOf(name)];
  bool has(String name) => _b64.containsKey(keyOf(name));
  int get count => _b64.length;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      version = p.getInt('logos_v') ?? 0;
      final m = jsonDecode(p.getString('logos') ?? '{}') as Map;
      _b64
        ..clear()
        ..addAll(m.map((k, v) => MapEntry('$k', '$v')));
      _bytes.clear();
      notifyListeners();
    } catch (_) {}
  }

  /// Called with the number kept in the developer's limits: one read, only when it moved.
  Future<void> sync(int v) async {
    if (v == version) return;
    try {
      final d = await FirebaseFirestore.instance.collection('meta').doc('logos').get();
      final m = d.data()?['m'];
      _b64.clear();
      _bytes.clear();
      if (m is Map) m.forEach((k, x) => _b64['$k'] = '$x');
      version = v;
      await _keep();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _keep() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('logos', jsonEncode(_b64));
    await p.setInt('logos_v', version);
  }

  /// A small square picture on white, light enough for hundreds of banks in one record.
  static String? shrink(Uint8List raw, {int side = 112, int quality = 82}) {
    try {
      final src = im.decodeImage(raw);
      if (src == null) return null;
      final scale = side / (src.width > src.height ? src.width : src.height);
      final w = (src.width * scale).round().clamp(1, side), h = (src.height * scale).round().clamp(1, side);
      final small = im.copyResize(src, width: w, height: h, interpolation: im.Interpolation.average);
      final out = im.Image(width: side, height: side, numChannels: 3);
      im.fill(out, color: im.ColorRgb8(255, 255, 255));
      im.compositeImage(out, small, dstX: (side - w) ~/ 2, dstY: (side - h) ~/ 2);
      return base64Encode(im.encodeJpg(out, quality: quality));
    } catch (_) {
      return null;
    }
  }

  /// A picture a shop puts on its own way of paying (its bank's mark, or the code to scan).
  static String? shrinkOwn(Uint8List raw) {
    try {
      final src = im.decodeImage(raw);
      if (src == null) return null;
      const side = 420;
      final big = src.width > src.height ? src.width : src.height;
      final small = big > side ? im.copyResize(src, width: src.width * side ~/ big, height: src.height * side ~/ big, interpolation: im.Interpolation.average) : src;
      final out = im.Image(width: small.width, height: small.height, numChannels: 3);
      im.fill(out, color: im.ColorRgb8(255, 255, 255));
      im.compositeImage(out, small);
      return base64Encode(im.encodeJpg(out, quality: 72));
    } catch (_) {
      return null;
    }
  }

  /// The developer alone: put (or take away, with null) a bank's picture for everyone.
  Future<bool> put(String name, String? b64) async {
    final k = keyOf(name);
    try {
      final db = FirebaseFirestore.instance;
      final v = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final batch = db.batch();
      batch.set(db.collection('meta').doc('logos'), {
        'm': {k: b64 ?? FieldValue.delete()}
      }, SetOptions(merge: true));
      batch.set(db.collection('meta').doc('config'), {'lv': v}, SetOptions(merge: true));
      await batch.commit();
      if (b64 == null) {
        _b64.remove(k);
      } else {
        _b64[k] = b64;
      }
      _bytes.remove(k);
      version = v;
      await _keep();
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }
}
