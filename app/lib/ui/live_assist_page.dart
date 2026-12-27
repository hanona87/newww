import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:tesseract_ocr/ocr_engine_config.dart';
import 'package:tesseract_ocr/tesseract_ocr.dart';

import '../ai/gallery_matcher.dart';
import '../ai/frame_source.dart';
import '../features/device/camera/esp32_cam_source.dart';
import '../features/recognition/detection/detection_overlay.dart';
import '../models/app_settings.dart';
import '../models/gallery_entry.dart';
import '../services/app_services.dart';
import '../services/decision_engine.dart';
import '../services/device_bridge.dart';
import '../services/model_loader.dart';
import 'app_strings.dart';
import 'app_theme.dart';

class LiveAssistPage extends StatefulWidget {
  const LiveAssistPage({
    required this.services,
    required this.settings,
    required this.onSettingsChanged,
    super.key,
  });

  final AppServices services;
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;

  @override
  State<LiveAssistPage> createState() => _LiveAssistPageState();
}

class _LiveAssistPageState extends State<LiveAssistPage>
    with WidgetsBindingObserver {
  CameraController? _camera;
  Esp32CamSource? _esp32Source;
  StreamSubscription<Uint8List>? _esp32FrameSubscription;
  Uint8List? _esp32Preview;
  late final TextEditingController _esp32UrlController;
  late final TextEditingController _esp32FocalController;
  FrameSource? _frameSource;
  LoadedDetector? _detector;
  StreamSubscription<DeviceTelemetry>? _telemetrySubscription;
  StreamSubscription<DeviceConnectionState>? _connectionSubscription;
  Timer? _assistTimer;
  late DecisionEngine _decisionEngine;
  String? _status;
  String? _lastAnnouncement;
  double? _distanceCentimeters;
  List<Detection> _detections = [];
  List<IdentityHint> _identities = const [];
  Size? _frameSize;
  bool _isProcessing = false;
  bool _isStarting = false;
  bool _modelAvailable = false;
  bool _linkLostAnnounced = false;
  int _scheduledFrame = 0;
  int? _lastInferenceMilliseconds;
  String _ocrText = '';
  bool _ocrRunning = false;
  int _esp32OcrFrame = 0;
  Map<String, String> _detectionMeasurements = const {};

  @override
  void initState() {
    super.initState();
    _esp32UrlController = TextEditingController(
      text: widget.settings.esp32CamUrl,
    );
    _esp32FocalController = TextEditingController(
      text: widget.settings.esp32FocalPixels.toString(),
    );
    WidgetsBinding.instance.addObserver(this);
    _decisionEngine = _createDecisionEngine(widget.settings);
    _telemetrySubscription = widget.services.deviceBridge.telemetry().listen(
      _onTelemetry,
    );
    _connectionSubscription = widget.services.deviceBridge
        .connectionStates()
        .listen(_onConnectionState);
    unawaited(_refreshModelAvailability());
  }

  @override
  void didUpdateWidget(covariant LiveAssistPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings != widget.settings) {
      _decisionEngine = _createDecisionEngine(widget.settings);
    }
    if (oldWidget.services.deviceBridge != widget.services.deviceBridge) {
      _telemetrySubscription?.cancel();
      _connectionSubscription?.cancel();
      _telemetrySubscription = widget.services.deviceBridge.telemetry().listen(
        _onTelemetry,
      );
      _connectionSubscription = widget.services.deviceBridge
          .connectionStates()
          .listen(_onConnectionState);
    }
  }

  DecisionEngine _createDecisionEngine(AppSettings settings) => DecisionEngine(
    minimumConfidence: settings.detectionConfidence,
    warningDistanceCm: settings.warningDistanceCm.toDouble(),
    criticalDistanceCm: settings.criticalDistanceCm.toDouble(),
    cooldown: Duration(milliseconds: settings.speechDebounceMs),
    phrases: widget.services.phrases,
  );

  Future<void> _refreshModelAvailability() async {
    final available = await widget.services.modelLoader.hasManifest();
    if (mounted) setState(() => _modelAvailable = available);
  }

  void _onTelemetry(DeviceTelemetry telemetry) {
    if (telemetry.distanceCentimeters == null || !mounted) return;
    setState(() => _distanceCentimeters = telemetry.distanceCentimeters);
    if (_assistTimer != null) unawaited(_announce(detections: const []));
  }

  void _onConnectionState(DeviceConnectionState state) {
    if (state != DeviceConnectionState.disconnected) {
      _linkLostAnnounced = false;
      return;
    }
    if (_linkLostAnnounced || !mounted) return;
    _linkLostAnnounced = true;
    final text = widget.services.phrases.render(
      'device_link_lost',
      widget.settings.languageCode,
    );
    setState(() => _status = text);
    unawaited(widget.services.speech.speak(text, widget.settings.languageCode));
  }

  Future<void> _startCamera() async {
    if (_isStarting || _camera != null) return;
    setState(() {
      _isStarting = true;
      _status = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw StateError('No camera is available on this device.');
      }
      final controller = CameraController(
        cameras.first,
        ResolutionPreset.low,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _camera = controller;
        _frameSource = PhoneCameraSource(controller);
      });
    } on CameraException catch (error) {
      await _reportCameraError(error.description ?? error.code);
    } on PlatformException catch (error) {
      await _reportCameraError(error.message ?? 'Camera permission denied.');
    } on StateError catch (error) {
      await _reportCameraError(error.message);
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Future<void> _reportCameraError(String message) async {
    if (mounted) setState(() => _status = 'Camera unavailable: $message');
    final phrase = widget.services.phrases.render(
      'camera_unavailable',
      widget.settings.languageCode,
    );
    await widget.services.speech.speak(phrase, widget.settings.languageCode);
  }

  Future<void> _startEsp32Camera() async {
    if (_isStarting || _frameSource != null) return;
    final uri = Uri.tryParse(_esp32UrlController.text.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      if (mounted) setState(() => _status = 'Enter a valid ESP32 stream URL.');
      return;
    }
    final focal = int.tryParse(_esp32FocalController.text.trim());
    if (focal == null || focal < 100) {
      if (mounted) {
        setState(() => _status = 'Focal length must be at least 100 pixels.');
      }
      return;
    }
    await widget.onSettingsChanged(
      widget.settings.copyWith(
        esp32CamUrl: uri.toString(),
        esp32FocalPixels: focal,
      ),
    );
    if (!mounted) return;
    setState(() {
      _isStarting = true;
      _status = 'Connecting to ESP32-CAM…';
    });
    try {
      final source = Esp32CamSource(uri);
      await source.start();
      if (!mounted) {
        await source.stop();
        return;
      }
      _esp32Source = source;
      _frameSource = source;
      _esp32FrameSubscription = source.frames.listen((frame) {
        if (mounted) setState(() => _esp32Preview = frame);
        _esp32OcrFrame++;
        if (_esp32OcrFrame % 20 == 0 && !_ocrRunning) {
          unawaited(_runOcr(frame));
        }
      });
      final firstFrame = await source.captureFrame();
      setState(() {
        _status = 'ESP32-CAM connected.';
        _esp32Preview = firstFrame;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _status = 'ESP32-CAM unavailable: $error');
    } finally {
      if (mounted) setState(() => _isStarting = false);
    }
  }

  Future<void> _startAssist() async {
    if (_frameSource == null || _assistTimer != null) return;
    try {
      _detector ??= await widget.services.modelLoader.load();
    } on FlutterError catch (error) {
      if (mounted) setState(() => _status = error.message);
      return;
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
      return;
    } on StateError catch (error) {
      if (mounted) setState(() => _status = error.message);
      return;
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Model runtime error: ${error.message}');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _modelAvailable = true;
      _status = AppStrings(widget.settings.languageCode).modelReady;
    });
    _scheduledFrame = 0;
    _assistTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      _scheduledFrame++;
      if (_scheduledFrame % widget.settings.processEveryNthFrame == 0) {
        unawaited(_analyzeCurrentFrame());
      }
    });
    await _analyzeCurrentFrame();
  }

  Future<void> _importModel() async {
    try {
      var replace = false;
      if (_modelAvailable) {
        replace =
            await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(
                  widget.settings.languageCode == 'ar'
                      ? 'استبدال النموذج؟'
                      : 'Replace installed model?',
                ),
                content: Text(
                  widget.settings.languageCode == 'ar'
                      ? 'سيُستبدل النموذج المحلي الحالي بعد التحقق من الحزمة.'
                      : 'The current local model will be replaced only after package validation.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(
                      widget.settings.languageCode == 'ar' ? 'إلغاء' : 'Cancel',
                    ),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(
                      widget.settings.languageCode == 'ar'
                          ? 'استبدال'
                          : 'Replace',
                    ),
                  ),
                ],
              ),
            ) ??
            false;
        if (!replace) return;
      }
      final imported = await widget.services.modelLoader.importColabZip(
        replace: replace,
      );
      if (!imported || !mounted) return;
      await _refreshModelAvailability();
      setState(() => _status = 'Verified Colab detector imported locally.');
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _status = 'Artifact rejected: ${error.message}');
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _status = 'Import failed: ${error.message}');
    }
  }

  Future<void> _analyzeCurrentFrame() async {
    final source = _frameSource;
    final detector = _detector;
    if (_isProcessing || source == null || detector == null) return;
    _isProcessing = true;
    final stopwatch = Stopwatch()..start();
    try {
      final bytes = await source.captureFrame();
      // Let the camera/UI pipeline publish the capture result before the
      // synchronous image/model work starts.
      await Future<void>.delayed(Duration.zero);
      final results = detector.detect(
        bytes,
        onImageSize: (width, height) {
          _frameSize = Size(width.toDouble(), height.toDouble());
        },
      );
      final identities = await _recognizeDetections(bytes, results);
      _updateMeasurements(results);
      stopwatch.stop();
      if (!mounted) return;
      setState(() {
        _detections = results;
        _identities = identities;
        _lastInferenceMilliseconds = stopwatch.elapsedMilliseconds;
        _status = results.isEmpty
            ? AppStrings(widget.settings.languageCode).noDetection
            : '${results.length} detections · ${stopwatch.elapsedMilliseconds} ms';
      });
      await _announce(detections: results, identities: identities);
    } on CameraException catch (error) {
      if (mounted) {
        setState(() => _status = 'Camera error: ${error.description}');
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _status = 'Image/model error: ${error.message}');
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _status = 'Model error: ${error.message}');
    } on PlatformException catch (error) {
      if (mounted) setState(() => _status = 'Device error: ${error.message}');
    } finally {
      _isProcessing = false;
    }
  }

  void _updateMeasurements(List<Detection> detections) {
    if (_frameSize == null) return;
    const referenceHeightsCm = <String, double>{
      'person': 170,
      'chair': 90,
      'door': 200,
      'car': 150,
      'bus': 300,
      'truck': 300,
      'bicycle': 110,
      'motorcycle': 110,
      'bottle': 25,
      'cup': 10,
      'laptop': 25,
      'tv': 60,
      'suitcase': 60,
    };
    final measurements = <String, String>{};
    for (final detection in detections) {
      final knownHeight = referenceHeightsCm[detection.label.toLowerCase()];
      final boxWidth = (detection.right - detection.left).clamp(
        0,
        _frameSize!.width,
      );
      final boxHeight = (detection.bottom - detection.top).clamp(
        0,
        _frameSize!.height,
      );
      if (knownHeight == null || boxHeight <= 0) continue;
      final distanceCm =
          knownHeight * widget.settings.esp32FocalPixels / boxHeight;
      if (!distanceCm.isFinite) continue;
      final estimatedWidthCm =
          boxWidth * distanceCm / widget.settings.esp32FocalPixels;
      final estimatedHeightCm =
          boxHeight * distanceCm / widget.settings.esp32FocalPixels;
      measurements[detection.label] =
          '${distanceCm.toStringAsFixed(0)} cm · '
          '${estimatedWidthCm.toStringAsFixed(0)}×'
          '${estimatedHeightCm.toStringAsFixed(0)} cm';
    }
    if (mounted) setState(() => _detectionMeasurements = measurements);
  }

  Future<void> _runOcr(Uint8List bytes) async {
    if (_ocrRunning) return;
    _ocrRunning = true;
    File? file;
    try {
      final directory = await getTemporaryDirectory();
      file = File(
        '${directory.path}/visionassist_ocr_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await file.writeAsBytes(bytes, flush: true);
      final language = widget.settings.languageCode == 'ar'
          ? 'ara+eng'
          : 'eng+ara';
      final text = await TesseractOcr.extractText(
        file.path,
        config: OCRConfig(
          language: language,
          engine: OCREngine.tesseract,
          options: const {TesseractConfig.pageSegMode: '11'},
        ),
      );
      final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (mounted && clean.isNotEmpty) setState(() => _ocrText = clean);
    } on Object catch (error) {
      if (mounted) setState(() => _status = 'OCR unavailable: $error');
    } finally {
      if (file != null) {
        try {
          await file.delete();
        } on Object {
          // Temporary OCR cleanup failure should not affect recognition.
        }
      }
      _ocrRunning = false;
    }
  }

  Future<List<IdentityHint>> _recognizeDetections(
    Uint8List frameBytes,
    List<Detection> detections,
  ) async {
    final embedder = widget.services.embedder;
    if (!embedder.isAvailable || detections.isEmpty) return const [];
    final entities = await widget.services.gallery.listEntries();
    final embeddings = await widget.services.gallery.listEmbeddings();
    if (entities.isEmpty || embeddings.isEmpty) return const [];
    final image = img.decodeImage(frameBytes);
    if (image == null) {
      throw const FormatException(
        'Captured image could not be decoded for matching.',
      );
    }
    final modelId = embedder.modelId;
    final matcher = GalleryMatcher(
      personThreshold: widget.settings.personSimilarity,
      objectThreshold: widget.settings.objectSimilarity,
    );
    final matches = <IdentityHint>[];
    for (final detection in detections) {
      final kind = detection.label.toLowerCase() == 'person'
          ? GalleryKind.person
          : GalleryKind.object;
      if (!entities.any((entity) => entity.kind == kind)) continue;
      final left = detection.left.floor().clamp(0, image.width);
      final top = detection.top.floor().clamp(0, image.height);
      final right = detection.right.ceil().clamp(0, image.width);
      final bottom = detection.bottom.ceil().clamp(0, image.height);
      if (right <= left || bottom <= top) continue;
      final crop = img.copyCrop(
        image,
        x: left,
        y: top,
        width: right - left,
        height: bottom - top,
      );
      final cropBytes = img.encodeJpg(crop, quality: 85);
      final vector = await embedder.embed(cropBytes);
      final match = matcher.match(
        query: vector.toList(growable: false),
        modelId: modelId,
        entities: entities,
        embeddings: embeddings,
        kind: kind,
      );
      final entity = match.entity;
      if (match.accepted && entity != null) {
        matches.add((
          label: detection.label,
          entityId: entity.id,
          kind: entity.kind.name,
          nameEn: entity.nameEn,
          nameAr: entity.nameAr,
          similarity: match.similarity,
        ));
      }
    }
    return matches;
  }

  List<OverlayBox> _overlayBoxes() => [
    for (final detection in _detections)
      OverlayBox(
        left: detection.left,
        top: detection.top,
        right: detection.right,
        bottom: detection.bottom,
        label: _overlayLabel(detection),
        confidence: detection.confidence,
        kind: _overlayKind(detection),
      ),
  ];

  String _overlayLabel(Detection detection) {
    for (final identity in _identities) {
      if (identity.label == detection.label) {
        return widget.settings.languageCode == 'ar'
            ? identity.nameAr
            : identity.nameEn;
      }
    }
    return detection.label;
  }

  // A generic YOLO detection is never drawn as a confirmed identity: only a
  // detection that matched an enrolled identity gets the person/object color.
  DetectionKind _overlayKind(Detection detection) {
    for (final identity in _identities) {
      if (identity.label == detection.label) {
        return identity.kind == 'person'
            ? DetectionKind.person
            : DetectionKind.object;
      }
    }
    return DetectionKind.generic;
  }

  Future<void> _announce({
    required List<Detection> detections,
    List<IdentityHint> identities = const [],
  }) async {
    final decision = _decisionEngine.decide(
      distanceCentimeters: _distanceCentimeters,
      detections: [
        for (final detection in detections)
          (
            label: detection.label,
            confidence: detection.confidence,
            area:
                (detection.right - detection.left) *
                (detection.bottom - detection.top),
          ),
      ],
      languageCode: widget.settings.languageCode,
      identities: identities,
      personSimilarity: widget.settings.personSimilarity,
      objectSimilarity: widget.settings.objectSimilarity,
    );
    if (decision == null) return;
    try {
      if (widget.settings.activityLoggingEnabled) {
        await widget.services.gallery.recordEvent(
          EventLogRecord.activity(
            category: decision.priority >= 400
                ? EventCategory.obstacleWarning
                : EventCategory.objectDetected,
            source: 'on_device',
            label: decision.eventKey,
            distanceCm: _distanceCentimeters,
          ),
        );
      }
      final announced = await widget.services.scheduler.announce(
        decision,
        languageCode: widget.settings.languageCode,
        settings: widget.settings,
      );
      if (announced && mounted) {
        setState(() => _lastAnnouncement = decision.text);
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() => _status = 'Announcement error: ${error.message}');
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Speech/device error: ${error.message}');
      }
    }
  }

  Future<void> _repeatLast() async {
    final repeated = await widget.services.scheduler.repeatLast(
      widget.settings.languageCode,
    );
    if (!repeated && mounted) {
      setState(() => _status = 'No announcement is available to repeat.');
    }
  }

  void _stopAssist() {
    _assistTimer?.cancel();
    _assistTimer = null;
    _detections = [];
    if (mounted) setState(() => _status = 'Assist is off.');
  }

  Future<void> _stopCamera() async {
    _stopAssist();
    final source = _frameSource;
    await _esp32FrameSubscription?.cancel();
    _esp32FrameSubscription = null;
    _esp32Source = null;
    _esp32Preview = null;
    _camera = null;
    _frameSource = null;
    await source?.stop();
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(_stopCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _assistTimer?.cancel();
    _esp32FrameSubscription?.cancel();
    _esp32UrlController.dispose();
    _esp32FocalController.dispose();
    _telemetrySubscription?.cancel();
    _connectionSubscription?.cancel();
    final source = _frameSource;
    if (source != null) unawaited(source.stop());
    _detector?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.settings.languageCode);
    final camera = _camera;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        AppHeroHeader(
          title: strings.assist,
          subtitle: strings.prototypeWarning,
          icon: Icons.visibility_rounded,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(
              avatar: const Icon(Icons.model_training_outlined, size: 18),
              label: Text(
                _modelAvailable
                    ? strings.modelReady
                    : strings.modelNotInstalled,
              ),
            ),
            Chip(
              avatar: const Icon(Icons.bluetooth_outlined, size: 18),
              label: Text(
                widget.services.deviceBridge.connectionState ==
                        DeviceConnectionState.mock
                    ? strings.mockConnected
                    : strings.deviceDisconnected,
              ),
            ),
            if (_distanceCentimeters != null)
              Chip(
                avatar: const Icon(Icons.sensors, size: 18),
                label: Text('${_distanceCentimeters!.toStringAsFixed(0)} cm'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        AppSectionCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Phone camera or ESP32-CAM MJPEG stream.',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _esp32UrlController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'ESP32-CAM MJPEG URL',
                  hintText: 'http://192.168.4.1:81/stream',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _esp32FocalController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Camera focal length (pixels)',
                  helperText: 'Used only for approximate measurements; calibrate for accurate dimensions.',
                ),
              ),
              const SizedBox(height: 12),
              if (camera != null && camera.value.isInitialized)
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: camera.value.aspectRatio,
                    child: _detections.isEmpty || _frameSize == null
                        ? CameraPreview(camera)
                        : DetectionOverlay(
                            sourceSize: _frameSize!,
                            boxes: _overlayBoxes(),
                            child: CameraPreview(camera),
                          ),
                  ),
                )
              else if (_esp32Preview != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: AspectRatio(
                    aspectRatio: 4 / 3,
                    child: _detections.isEmpty || _frameSize == null
                        ? Image.memory(
                            _esp32Preview!,
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                          )
                        : DetectionOverlay(
                            sourceSize: _frameSize!,
                            boxes: _overlayBoxes(),
                            child: Image.memory(
                              _esp32Preview!,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                            ),
                          ),
                  ),
                )
              else
                Container(
                  height: 220,
                  decoration: BoxDecoration(
                    gradient: AppGradients.hero,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.camera_alt_outlined,
                      size: 60,
                      color: Colors.white70,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              if (!_modelAvailable) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    strings.modelMissingCTA,
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _importModel,
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(strings.importModel),
                ),
              ] else
                TextButton.icon(
                  onPressed: _importModel,
                  icon: const Icon(Icons.update),
                  label: Text(strings.replaceModel),
                ),
              const SizedBox(height: 14),
              if (camera == null && _esp32Source == null)
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    GradientButton(
                      label: strings.cameraStart,
                      icon: Icons.camera_alt_rounded,
                      onPressed: _isStarting ? null : _startCamera,
                    ),
                    OutlinedButton.icon(
                      onPressed: _isStarting ? null : _startEsp32Camera,
                      icon: const Icon(Icons.wifi_tethering_rounded),
                      label: const Text('Connect ESP32-CAM'),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    GradientButton(
                      label: strings.assistStart,
                      icon: Icons.play_arrow_rounded,
                      expand: false,
                      height: 50,
                      onPressed: _assistTimer == null ? _startAssist : null,
                    ),
                    OutlinedButton.icon(
                      onPressed: _assistTimer == null ? null : _stopAssist,
                      icon: const Icon(Icons.stop_rounded),
                      label: Text(strings.assistStop),
                    ),
                    OutlinedButton(
                      onPressed: _detector == null
                          ? null
                          : _analyzeCurrentFrame,
                      child: Text(strings.analyzeFrame),
                    ),
                    TextButton(
                      onPressed: _stopCamera,
                      child: Text(strings.stopCamera),
                    ),
                  ],
                ),
              if (_status != null) ...[
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: StatusPill(message: _status!),
                ),
              ],
              if (_ocrText.isNotEmpty) ...[
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.text_fields_rounded),
                  title: const Text('OCR text'),
                  subtitle: Text(_ocrText),
                ),
              ],
              if (_lastAnnouncement != null) ...[
                const SizedBox(height: 6),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.campaign_outlined,
                    color: AppColors.violet,
                  ),
                  title: Text(
                    strings.lastAnnouncement,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.textDark,
                    ),
                  ),
                  subtitle: Semantics(
                    liveRegion: true,
                    child: Text(_lastAnnouncement!),
                  ),
                  trailing: IconButton(
                    tooltip: strings.repeatLast,
                    onPressed: _repeatLast,
                    icon: const Icon(Icons.replay),
                  ),
                ),
              ],
              if (_lastInferenceMilliseconds != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Inference + capture: $_lastInferenceMilliseconds ms '
                    '(speech latency requires separate device measurement).',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_detections.isNotEmpty) ...[
          const SizedBox(height: 16),
          AppSectionCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final detection in _detections)
                  ListTile(
                    leading: const Icon(Icons.center_focus_strong),
                    title: Text(detection.label),
                    subtitle: Text(
                      '${(detection.confidence * 100).toStringAsFixed(1)}%'
                      '${_detectionMeasurements[detection.label] == null ? '' : ' · ${_detectionMeasurements[detection.label]}'}',
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
