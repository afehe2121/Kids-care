import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Text-to-speech with the device voices. lang: 'en-US' or 'ar'. Returns false when no voice is available.
final _tts = FlutterTts();
String? _cur;

Future<bool> speak(String text, String lang) async {
  try {
    if (_cur != lang) {
      final ok = await _tts.isLanguageAvailable(lang);
      if (ok == false || ok == 0) return false;
      await _tts.setLanguage(lang);
      await _tts.setSpeechRate(lang == 'en-US' ? 0.4 : 0.45);
      _cur = lang;
    }
    await _tts.stop();
    await _tts.speak(text);
    return true;
  } catch (e) {
    debugPrint('tts: $e');
    return false;
  }
}
