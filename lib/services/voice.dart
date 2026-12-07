import 'package:speech_to_text/speech_to_text.dart';

/// The phone's own speech recognition, in Arabic: he speaks the line and it is written for him.
class Voice {
  Voice._();
  static final Voice I = Voice._();
  final SpeechToText _s = SpeechToText();
  bool _ready = false;

  bool get listening => _s.isListening;

  Future<bool> start(void Function(String words, bool done) onWords) async {
    try {
      if (!_ready) _ready = await _s.initialize();
      if (!_ready) return false;
      // an Arabic voice when the phone has one
      String? locale;
      try {
        final ls = await _s.locales();
        final ar = ls.where((l) => l.localeId.toLowerCase().startsWith('ar')).toList();
        if (ar.isNotEmpty) {
          locale = (ar.firstWhere((l) => l.localeId.toLowerCase().contains('sa'), orElse: () => ar.first)).localeId;
        }
      } catch (_) {}
      await _s.listen(
        onResult: (r) => onWords(r.recognizedWords, r.finalResult),
        localeId: locale ?? 'ar_SA',
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _s.stop();
    } catch (_) {}
  }
}
