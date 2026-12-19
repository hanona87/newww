import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/app_settings.dart';
import '../models/gallery_entry.dart';
import '../services/app_services.dart';
import '../services/decision_engine.dart';
import '../services/device_bridge.dart';
import '../services/model_loader.dart';
import 'app_strings.dart';
import 'app_theme.dart';

class TestLabPage extends StatefulWidget {
  const TestLabPage({
    required this.services,
    required this.settings,
    super.key,
  });

  final AppServices services;
  final AppSettings settings;

  @override
  State<TestLabPage> createState() => _TestLabPageState();
}

class _ScoredCase {
  const _ScoredCase({
    required this.photo,
    required this.expected,
    this.predicted,
    this.confidence,
  });

  final Uint8List photo;
  final String expected;
  final String? predicted;
  final double? confidence;

  _ScoredCase withPrediction(Detection? detection) => _ScoredCase(
    photo: photo,
    expected: expected,
    predicted: detection?.label,
    confidence: detection?.confidence,
  );

  bool get correct => predicted?.toLowerCase() == expected.toLowerCase();
}

class _TestLabPageState extends State<TestLabPage> {
  final _picker = ImagePicker();
  final List<_ScoredCase> _cases = [];
  StreamSubscription<DeviceTelemetry>? _telemetrySubscription;
  StreamSubscription<DeviceConnectionState>? _connectionSubscription;
  LoadedDetector? _detector;
  List<_ScoredCase> _scoredCases = [];
  String? _expectedClass;
  String? _status;
  double _sliderDistance = 300;
  DeviceTelemetry? _telemetry;
  DeviceConnectionState _connectionState = DeviceConnectionState.disconnected;
  bool _isEvaluating = false;
  bool _modelAvailable = false;
  AssistDecision? _lastDecision;

  @override
  void initState() {
    super.initState();
    _connectionState = widget.services.deviceBridge.connectionState;
    unawaited(_refreshModelAvailability());
    _telemetrySubscription = widget.services.deviceBridge.telemetry().listen(
      _onTelemetry,
    );
    _connectionSubscription = widget.services.deviceBridge
        .connectionStates()
        .listen((state) {
          if (mounted) setState(() => _connectionState = state);
        });
  }

  Future<void> _refreshModelAvailability() async {
    final available = await widget.services.modelLoader.hasManifest();
    if (mounted) setState(() => _modelAvailable = available);
  }

  void _onTelemetry(DeviceTelemetry telemetry) {
    if (!mounted) return;
    setState(() => _telemetry = telemetry);
    final settings = widget.settings;
    final engine = DecisionEngine(
      minimumConfidence: settings.detectionConfidence,
      warningDistanceCm: settings.warningDistanceCm.toDouble(),
      criticalDistanceCm: settings.criticalDistanceCm.toDouble(),
      cooldown: Duration(milliseconds: settings.speechDebounceMs),
      phrases: widget.services.phrases,
    );
    final decision = engine.decide(
      distanceCentimeters: telemetry.distanceCentimeters,
      detections: const [],
      languageCode: settings.languageCode,
    );
    if (decision == null) return;
    _lastDecision = decision;
    unawaited(
      widget.services.scheduler.announce(
        decision,
        languageCode: settings.languageCode,
        settings: settings,
      ),
    );
    unawaited(
      widget.settings.activityLoggingEnabled
          ? widget.services.gallery.recordEvent(
              EventLogRecord.activity(
                category: EventCategory.obstacleWarning,
                source: 'mock',
                label: decision.eventKey,
                distanceCm: _sliderDistance,
              ),
            )
          : Future<void>.value(),
    );
  }

  Future<void> _connectMock() async {
    await widget.services.deviceBridge.connect();
    if (mounted) {
      setState(
        () => _status = 'Mock connected. No physical device is attached.',
      );
    }
  }

  Future<void> _setMockDistance(double value) async {
    _sliderDistance = value;
    await widget.services.deviceBridge.setMockDistanceCm(value.round());
    if (mounted) setState(() {});
  }

  Future<void> _pickTestPhotos() async {
    final expected = _expectedClass;
    if (expected == null) {
      setState(
        () =>
            _status = 'Load a verified detector before selecting test labels.',
      );
      return;
    }
    try {
      final files = await _picker.pickMultiImage(
        imageQuality: 100,
        maxWidth: 1600,
      );
      if (files.isEmpty) return;
      final photos = await Future.wait(files.map((file) => file.readAsBytes()));
      if (!mounted) return;
      setState(() {
        _cases.addAll(
          photos.map((photo) => _ScoredCase(photo: photo, expected: expected)),
        );
        _scoredCases = [];
        _status = '${photos.length} local test images added as "$expected".';
      });
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Test image picker error: ${error.message}');
      }
    }
  }

  Future<void> _loadDetector() async {
    try {
      _detector ??= await widget.services.modelLoader.load();
      if (!mounted) return;
      setState(() {
        _modelAvailable = true;
        _expectedClass ??= _detector!.classNames.first;
        _status = 'Verified detector ready for local evaluation.';
      });
    } on StateError catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Model runtime error: ${error.message}');
      }
    }
  }

  Future<void> _importModel() async {
    try {
      final imported = await widget.services.modelLoader.importColabZip();
      if (!mounted || !imported) return;
      await _refreshModelAvailability();
      setState(() => _status = 'Verified Colab detector imported locally.');
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _status = 'Artifact rejected: ${error.message}');
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'File import failed: ${error.message}');
      }
    }
  }

  Future<void> _runEvaluation() async {
    if (_cases.isEmpty || _isEvaluating) return;
    setState(() {
      _isEvaluating = true;
      _status = null;
    });
    try {
      _detector ??= await widget.services.modelLoader.load();
      final scored = <_ScoredCase>[];
      for (final testCase in _cases) {
        final detections = _detector!.detect(testCase.photo);
        final top = detections.isEmpty
            ? null
            : detections.reduce(
                (left, right) =>
                    left.confidence >= right.confidence ? left : right,
              );
        scored.add(testCase.withPrediction(top));
      }
      final now = DateTime.now().toUtc();
      final correct = scored.where((item) => item.correct).length;
      final report = {
        'created_at': now.toIso8601String(),
        'model_version': await widget.services.modelLoader.modelVersion(),
        'total': scored.length,
        'correct': correct,
        'accuracy': scored.isEmpty ? null : correct / scored.length,
        'cases': [
          for (final item in scored)
            {
              'expected': item.expected,
              'predicted': item.predicted,
              'confidence': item.confidence,
              'correct': item.correct,
            },
        ],
        'privacy': 'No test image bytes are included in this report.',
      };
      final record = TestRunRecord(
        id: now.microsecondsSinceEpoch.toString(),
        startedAt: now,
        completedAt: now,
        total: scored.length,
        correct: correct,
        modelVersion: await widget.services.modelLoader.modelVersion(),
        reportJson: jsonEncode(report),
      );
      await widget.services.gallery.saveTestRun(record);
      await widget.services.gallery.recordEvent(
        EventLogRecord(
          id: null,
          timestamp: now,
          eventType: 'test_run',
          source: 'test_lab',
          score: scored.isEmpty ? null : record.accuracy,
        ),
      );
      if (!mounted) return;
      setState(() {
        _scoredCases = scored;
        _status = 'Measured on ${scored.length} labeled local images.';
      });
    } on StateError catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _status = error.message);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Evaluation runtime error: ${error.message}');
      }
    } finally {
      if (mounted) setState(() => _isEvaluating = false);
    }
  }

  Future<void> _exportReport() async {
    if (_scoredCases.isEmpty) return;
    final correct = _scoredCases.where((item) => item.correct).length;
    final report = {
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'model_version': await widget.services.modelLoader.modelVersion(),
      'total': _scoredCases.length,
      'correct': correct,
      'accuracy_percent': 100 * correct / _scoredCases.length,
      'cases': [
        for (final item in _scoredCases)
          {
            'expected': item.expected,
            'predicted': item.predicted,
            'confidence': item.confidence,
            'correct': item.correct,
          },
      ],
      'privacy': 'Images and personal data are excluded.',
    };
    await SharePlus.instance.share(
      ShareParams(
        subject: 'VisionAssist measured accuracy report',
        text: const JsonEncoder.withIndent('  ').convert(report),
      ),
    );
  }

  @override
  void dispose() {
    _telemetrySubscription?.cancel();
    _connectionSubscription?.cancel();
    _detector?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.settings.languageCode);
    final bridge = widget.services.deviceBridge;
    final isArabic = strings.isArabic;
    final accuracy = _scoredCases.isEmpty
        ? null
        : _scoredCases.where((item) => item.correct).length /
              _scoredCases.length;
    final connected = _connectionState != DeviceConnectionState.disconnected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        AppHeroHeader(
          title: strings.testLab,
          subtitle: strings.mockOnly,
          icon: Icons.science_rounded,
        ),
        const SizedBox(height: 16),
        AppSectionCard(
          title: isArabic ? 'محاكاة الجهاز' : 'Device simulation',
          icon: Icons.developer_board,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      strings.simulated,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                  ),
                  Chip(
                    avatar: Icon(
                      connected
                          ? Icons.bluetooth_connected
                          : Icons.bluetooth_disabled,
                      size: 16,
                    ),
                    label: Text(
                      connected
                          ? strings.deviceConnected
                          : strings.deviceDisconnected,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (!connected)
                GradientButton(
                  label: strings.connectMock,
                  icon: Icons.bluetooth_connected_rounded,
                  onPressed: _connectMock,
                )
              else
                OutlinedButton(
                  onPressed: bridge.disconnect,
                  child: Text(strings.disconnectMock),
                ),
              const SizedBox(height: 16),
              Text(
                _telemetry == null
                    ? 'Heartbeat: -- · Battery: -- · Distance: --'
                    : 'Heartbeat: ${_telemetry!.heartbeatId} · '
                          'Battery: ${_telemetry!.batteryPercent ?? '--'}% · '
                          'Distance: ${_telemetry!.distanceCentimeters?.toStringAsFixed(0) ?? '--'} cm',
                semanticsLabel:
                    'Device heartbeat, battery and distance status',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 6),
              Semantics(
                label: strings.obstacleDistance,
                value: '${_sliderDistance.round()} cm',
                child: Slider(
                  value: _sliderDistance,
                  min: 0,
                  max: 300,
                  divisions: 300,
                  label: '${_sliderDistance.round()} cm',
                  onChanged: connected
                      ? (value) => setState(() => _sliderDistance = value)
                      : null,
                  onChangeEnd: connected ? _setMockDistance : null,
                ),
              ),
              Text(
                _sliderDistance <= widget.settings.criticalDistanceCm
                    ? '${strings.critical}: ${_sliderDistance.round()} cm'
                    : _sliderDistance <= widget.settings.warningDistanceCm
                    ? '${strings.warning}: ${_sliderDistance.round()} cm'
                    : '${strings.safeDistance}: ${_sliderDistance.round()} cm',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.indigo,
                ),
              ),
              if (_lastDecision != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: StatusPill(
                    message: 'Last spoken warning: ${_lastDecision!.text}',
                    icon: Icons.campaign_outlined,
                    tone: StatusTone.warning,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppSectionCard(
          title: isArabic ? 'كاشف الأجسام' : 'Detector',
          icon: Icons.model_training_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_modelAvailable)
                GradientButton(
                  label: strings.loadDetector,
                  icon: Icons.download_rounded,
                  onPressed: _loadDetector,
                )
              else ...[
                Text(
                  strings.modelMissingCTA,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _importModel,
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(strings.importModel),
                ),
              ],
              if (_detector != null) ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _expectedClass,
                  decoration: InputDecoration(
                    labelText: strings.testCaseExpected,
                  ),
                  items: [
                    for (final name in _detector!.classNames)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) => setState(() => _expectedClass = value),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _pickTestPhotos,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(strings.addTestImages),
                ),
                const SizedBox(height: 12),
                Text(
                  '${strings.testImages}: ${_cases.length}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppSectionCard(
          title: isArabic ? 'التقييم' : 'Evaluation',
          icon: Icons.assessment_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GradientButton(
                label: strings.runEvaluation,
                icon: Icons.play_arrow_rounded,
                onPressed: _isEvaluating ? null : _runEvaluation,
              ),
              if (accuracy != null) ...[
                const SizedBox(height: 18),
                Semantics(
                  liveRegion: true,
                  label:
                      '${strings.accuracy} ${(accuracy * 100).toStringAsFixed(1)}%',
                  child: Center(
                    child: Text(
                      '${(accuracy * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: AppColors.violet,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Center(
                  child: Text(
                    '${strings.accuracy} · '
                    '${_scoredCases.where((item) => item.correct).length}/${_scoredCases.length}',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _exportReport,
                  icon: const Icon(Icons.ios_share),
                  label: Text(strings.exportReport),
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'A measured accuracy score appears only after running labeled images.',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_status != null) ...[
          const SizedBox(height: 16),
          Semantics(liveRegion: true, child: StatusPill(message: _status!)),
        ],
        if (bridge is MockDeviceBridge && bridge.lastVibrationCommand != null) ...[
          const SizedBox(height: 16),
          AppSectionCard(
            title: strings.vibration,
            icon: Icons.vibration,
            child: SelectableText(
              'Mock vibration command: ${bridge.lastVibrationCommand!.trim()}',
              style: const TextStyle(color: AppColors.textMuted),
            ),
          ),
        ],
        if (_scoredCases.isNotEmpty) ...[
          const SizedBox(height: 16),
          AppSectionCard(
            title: strings.testImages,
            icon: Icons.checklist_rounded,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final item in _scoredCases)
                  ListTile(
                    leading: Icon(
                      item.correct
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: item.correct
                          ? AppColors.mint
                          : AppColors.red,
                    ),
                    title: Text(
                      '${item.expected} → ${item.predicted ?? 'no detection'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                      ),
                    ),
                    subtitle: Text(
                      item.confidence == null
                          ? 'No prediction'
                          : 'Confidence ${(item.confidence! * 100).toStringAsFixed(1)}%',
                      style: const TextStyle(color: AppColors.textMuted),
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
