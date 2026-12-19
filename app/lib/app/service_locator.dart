import 'dart:convert';

import '../ai/gallery_matcher.dart';
import '../data/gallery_repository.dart';
import '../models/app_settings.dart';
import '../services/app_services.dart';
import '../services/device_bridge.dart';
import '../services/model_loader.dart';
import '../services/phrase_catalog.dart';
import '../services/speech_service.dart';

/// Centralized, explicit construction of the app's services.
///
/// This is intentionally a tiny hand-written locator rather than a DI package:
/// the app is small and `AppServices` already models the dependency graph. The
/// locator's job is only to assemble that graph once during bootstrap so widgets
/// never construct services inline.
class ServiceLocator {
  ServiceLocator._({required this.services, required this.settings});

  final AppServices services;
  final AppSettings settings;

  static ServiceLocator? _current;

  static bool get isInitialized => _current != null;

  static ServiceLocator get instance {
    final current = _current;
    if (current == null) {
      throw StateError('ServiceLocator.initialize() has not completed yet.');
    }
    return current;
  }

  /// Opens the local database, loads settings, and assembles [AppServices].
  ///
  /// The default device bridge is the [MockDeviceBridge]; a real HC-05 adapter
  /// is not wired in until a Classic-SPP transport and physical hardware are
  /// available (see docs/HARDWARE_INTEGRATION.md).
  static Future<ServiceLocator> initialize({
    DeviceBridge? deviceBridge,
    Embedder embedder = const EmbedderUnavailable(),
  }) async {
    final gallery = await SqliteGalleryRepository.open();
    final settings = await gallery.loadSettings();
    final phrases = await _loadPhrases(gallery);
    final speech = FlutterSpeechService();
    await speech.configure(settings);
    final services = AppServices(
      gallery: gallery,
      deviceBridge: deviceBridge ?? MockDeviceBridge(),
      speech: speech,
      modelLoader: ModelLoader(repository: gallery),
      phrases: phrases,
      embedder: embedder,
    );
    return _current = ServiceLocator._(services: services, settings: settings);
  }

  static Future<PhraseCatalog> _loadPhrases(GalleryRepository gallery) async {
    final installed = await gallery.loadArtifact();
    if (installed == null) return PhraseCatalog.load();
    final manifest = jsonDecode(installed.manifestJson);
    final phraseMap = manifest is Map<String, dynamic>
        ? manifest['phrases']
        : null;
    return phraseMap is Map<String, dynamic>
        ? PhraseCatalog.fromMap(phraseMap)
        : PhraseCatalog.load();
  }
}
