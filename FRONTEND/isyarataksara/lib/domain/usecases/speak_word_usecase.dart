import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:flutter/services.dart';

class SpeakWordUseCase {
  SpeakWordUseCase(this._tts);

  final FlutterTts _tts;
  static const MethodChannel _nativeTts = MethodChannel('isyarataksara/tts');
  Future<void> _configure() async {
    try {
      await _tts.setLanguage('id-ID');
    } catch (_) {
      // Keep the device's default voice when Indonesian is unavailable.
    }
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(0.9);
    await _tts.setPitch(1.0);
  }

  Future<void> call(String word) async {
    if (word.trim().isEmpty) return;
    final cleanWord = word.replaceAll(RegExp(r'\s+'), '');
    if (Platform.isAndroid) {
      try {
        await _nativeTts.invokeMethod<bool>('stop');
        final played = await _nativeTts.invokeMethod<bool>('speak', {
          'text': cleanWord,
        });
        if (played == true) return;
      } catch (_) {
        // Fall back to flutter_tts if the native Android channel is unavailable.
      }
    }

    try {
      await _tts.stop();
      await _configure();
      _tts.setErrorHandler((_) {});
      await _tts.speak(cleanWord);
    } catch (_) {
      // Audio is best effort; never block the result page.
    }
  }
}
