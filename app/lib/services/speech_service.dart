import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/app_settings.dart';

abstract interface class SpeechService {
  Future<String?> speak(String text, String languageCode);
  Future<void> stop();
  Future<void> configure(AppSettings settings);
}

class FlutterSpeechService implements SpeechService {
  FlutterSpeechService([FlutterTts? engine]) : _engine = engine ?? FlutterTts();

  final FlutterTts _engine;

  @override
  Future<String?> speak(String text, String languageCode) async {
    final locale = switch (languageCode) {
      'ar' => 'ar-SA',
      'en' => 'en-US',
      _ => throw ArgumentError.value(languageCode, 'languageCode'),
    };
    try {
      final available = await _engine.isLanguageAvailable(locale);
      if (available == false && languageCode == 'ar') {
        await _engine.setLanguage('en-US');
        await _engine.speak(
          'Arabic voice is unavailable. Install an Arabic voice in device settings.',
        );
        return 'Arabic voice is unavailable. Install an Arabic voice in device settings.';
      }
      if (available == false) {
        throw StateError(
          'The selected text-to-speech voice is unavailable: $locale',
        );
      }
      await _engine.setLanguage(locale);
      await _engine.speak(text);
      return null;
    } on PlatformException {
      if (languageCode != 'ar') rethrow;
      await _engine.setLanguage('en-US');
      await _engine.speak(
        'Arabic voice is unavailable. Install an Arabic voice in device settings.',
      );
      return 'Arabic voice is unavailable. Install an Arabic voice in device settings.';
    }
  }

  @override
  Future<void> configure(AppSettings settings) async {
    await _engine.setVolume(1.0);
    await _engine.setSpeechRate(settings.speechRate);
    await _engine.setPitch(settings.speechPitch);
    try {
      await _engine.setQueueMode(1);
    } on PlatformException {
      // Queue flushing is unavailable on some platforms.
    } on MissingPluginException {
      // Queue flushing is unavailable on some platforms.
    }
    await _selectBestVoice(settings.languageCode);
    await _engine.awaitSpeakCompletion(true);
  }

  Future<void> _selectBestVoice(String languageCode) async {
    final locale = languageCode == 'ar' ? 'ar' : 'en';
    try {
      final voices = await _engine.getVoices;
      if (voices is! List) return;
      for (final voice in voices) {
        if (voice is! Map) continue;
        final voiceLocale = (voice['locale'] ?? '').toString().toLowerCase();
        if (!voiceLocale.startsWith(locale)) continue;
        final name = voice['name']?.toString();
        if (name == null || name.isEmpty) continue;
        await _engine.setVoice({
          'name': name,
          'locale': voice['locale'].toString(),
        });
        return;
      }
    } on PlatformException {
      // Voice selection is optional; the platform default is used.
    } on MissingPluginException {
      // Voice selection is unavailable on this platform.
    }
  }

  @override
  Future<void> stop() async {
    await _engine.stop();
  }
}

class RecordingSpeechService implements SpeechService {
  final List<({String text, String languageCode})> utterances = [];

  @override
  Future<String?> speak(String text, String languageCode) async {
    utterances.add((text: text, languageCode: languageCode));
    return null;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> configure(AppSettings settings) async {}
}
