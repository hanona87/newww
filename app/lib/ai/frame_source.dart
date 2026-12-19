import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';

/// Captures frames for the detection pipeline.
///
/// Implementations: [PhoneCameraSource] (device camera) and
/// `Esp32CamSource` (external HTTP stream, see
/// `lib/features/device/camera/esp32_cam_source.dart`).
abstract interface class FrameSource {
  Future<void> start();
  Future<Uint8List> captureFrame();
  Future<void> stop();
}

/// A [FrameSource] that can also push frames as they arrive, so the scheduler
/// can process frames without polling `captureFrame()`.
abstract interface class StreamingFrameSource implements FrameSource {
  Stream<Uint8List> get frames;
}

class PhoneCameraSource implements FrameSource {
  PhoneCameraSource(this.controller);

  final CameraController controller;

  @override
  Future<void> start() async {
    if (!controller.value.isInitialized) {
      await controller.initialize();
    }
  }

  @override
  Future<Uint8List> captureFrame() async {
    if (!controller.value.isInitialized) {
      throw StateError('Phone camera source is not initialized.');
    }
    final image = await controller.takePicture();
    return image.readAsBytes();
  }

  @override
  Future<void> stop() async {
    if (controller.value.isInitialized) await controller.dispose();
  }
}
