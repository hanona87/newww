import 'package:flutter/services.dart';

import '../models/app_settings.dart';
import 'decision_engine.dart';
import 'device_bridge.dart';
import 'speech_service.dart';

class SpeechScheduler {
  SpeechScheduler({required this.speech, required this.deviceBridge});

  final SpeechService speech;
  final DeviceBridge deviceBridge;
  final Map<String, DateTime> _lastSpoken = {};
  AssistDecision? _lastDecision;
  int? _activePriority;

  AssistDecision? get lastDecision => _lastDecision;

  Future<bool> announce(
    AssistDecision decision, {
    required String languageCode,
    required AppSettings settings,
    DateTime? now,
  }) async {
    final time = now ?? DateTime.now();
    final previous = _lastSpoken[decision.eventKey];
    if (previous != null &&
        time.difference(previous) <
            Duration(milliseconds: settings.speechDebounceMs)) {
      return false;
    }
    if (_activePriority != null && decision.priority <= _activePriority!) {
      return false;
    }
    if (_activePriority != null) await speech.stop();

    _activePriority = decision.priority;
    _lastSpoken[decision.eventKey] = time;
    _lastDecision = decision;
    try {
      try {
        await HapticFeedback.selectionClick();
      } on MissingPluginException {
        // Haptic feedback is unavailable on some web browsers.
      }
      final pattern = switch (decision.eventKey) {
        'critical_obstacle' => VibrationPattern.critical,
        'obstacle_warning' => VibrationPattern.warn,
        _ => null,
      };
      if (pattern != null &&
          deviceBridge.connectionState != DeviceConnectionState.disconnected) {
        await deviceBridge.sendVibration(
          VibrationCommand(
            pattern: pattern,
            intensity: settings.vibrationIntensity,
            durationMilliseconds: pattern == VibrationPattern.critical
                ? 300
                : 180,
          ),
        );
      }
      await speech.speak(decision.text, languageCode);
      return true;
    } finally {
      _activePriority = null;
    }
  }

  Future<bool> repeatLast(String languageCode) async {
    final decision = _lastDecision;
    if (decision == null) return false;
    await speech.speak(decision.text, languageCode);
    return true;
  }
}
