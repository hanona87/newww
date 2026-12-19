import '../data/gallery_repository.dart';
import '../ai/gallery_matcher.dart';
import 'device_bridge.dart';
import 'model_loader.dart';
import 'phrase_catalog.dart';
import 'speech_scheduler.dart';
import 'speech_service.dart';

class AppServices {
  AppServices({
    required this.gallery,
    required this.deviceBridge,
    required this.speech,
    required this.modelLoader,
    this.phrases = const PhraseCatalog.builtIn(),
    this.embedder = const EmbedderUnavailable(),
  }) : scheduler = SpeechScheduler(speech: speech, deviceBridge: deviceBridge);

  final GalleryRepository gallery;
  final DeviceBridge deviceBridge;
  final SpeechService speech;
  final ModelLoader modelLoader;
  final PhraseCatalog phrases;
  final Embedder embedder;
  final SpeechScheduler scheduler;
}
