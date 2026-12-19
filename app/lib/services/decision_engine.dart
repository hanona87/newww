import 'package:flutter/services.dart';

import 'phrase_catalog.dart';
import 'speech_service.dart';

typedef DetectionHint = ({String label, double confidence, double area});
typedef IdentityHint = ({
  String label,
  String entityId,
  String kind,
  String nameEn,
  String nameAr,
  double similarity,
});

class AssistDecision {
  const AssistDecision(this.eventKey, this.text, this.priority);

  final String eventKey;
  final String text;
  final int priority;
}

class DecisionEngine {
  DecisionEngine({
    this.minimumConfidence = 0.35,
    this.warningDistanceCm = 60,
    this.criticalDistanceCm = 30,
    this.cooldown = const Duration(milliseconds: 2500),
    this.phrases = const PhraseCatalog.builtIn(),
  });

  final double minimumConfidence;
  final double warningDistanceCm;
  final double criticalDistanceCm;
  final Duration cooldown;
  final PhraseCatalog phrases;
  final Map<String, DateTime> _lastAnnounced = {};

  AssistDecision? decide({
    required double? distanceCentimeters,
    required List<DetectionHint> detections,
    required String languageCode,
    List<IdentityHint> identities = const [],
    double personSimilarity = 0.6,
    double objectSimilarity = 0.6,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    if (distanceCentimeters != null &&
        distanceCentimeters <= criticalDistanceCm) {
      return _withCooldown(
        AssistDecision(
          'critical_obstacle',
          phrases.render('critical_obstacle', languageCode),
          500,
        ),
        currentTime,
      );
    }
    if (distanceCentimeters != null &&
        distanceCentimeters <= warningDistanceCm) {
      return _withCooldown(
        AssistDecision(
          'obstacle_warning',
          phrases.render('obstacle_warning', languageCode),
          400,
        ),
        currentTime,
      );
    }

    final usableDetections = detections
        .where(
          (detection) =>
              detection.confidence >= minimumConfidence &&
              detection.confidence.isFinite &&
              detection.area.isFinite &&
              detection.area >= 0,
        )
        .toList();
    final navigationHazard =
        usableDetections
            .where((detection) => _navigationPriority(detection.label) > 0)
            .toList()
          ..sort((a, b) {
            final priority =
                _navigationPriority(b.label) - _navigationPriority(a.label);
            if (priority != 0) return priority;
            final area = b.area.compareTo(a.area);
            return area != 0 ? area : b.confidence.compareTo(a.confidence);
          });
    if (navigationHazard.isNotEmpty) {
      final detection = navigationHazard.first;
      final label = detection.label.toLowerCase();
      return _withCooldown(
        AssistDecision(
          'hazard:$label',
          phrases.render(
            'class_detected',
            languageCode,
            values: {
              'label': phrases.className(label, 'en'),
              'label_ar': phrases.className(label, 'ar'),
            },
          ),
          350,
        ),
        currentTime,
      );
    }

    final acceptedIdentity =
        identities.where((identity) {
          final threshold = identity.kind == 'person'
              ? personSimilarity
              : objectSimilarity;
          return identity.similarity.isFinite &&
              identity.similarity >= threshold &&
              identity.similarity <= 1;
        }).toList()..sort((a, b) {
          final personPriority =
              (b.kind == 'person' ? 1 : 0) - (a.kind == 'person' ? 1 : 0);
          return personPriority != 0
              ? personPriority
              : b.similarity.compareTo(a.similarity);
        });
    if (acceptedIdentity.isNotEmpty) {
      final identity = acceptedIdentity.first;
      final isPerson = identity.kind == 'person';
      return _withCooldown(
        AssistDecision(
          'identity:${identity.entityId}',
          phrases.render(
            isPerson ? 'person_recognized' : 'object_recognized',
            languageCode,
            values: {'name_en': identity.nameEn, 'name_ar': identity.nameAr},
          ),
          isPerson ? 300 : 250,
        ),
        currentTime,
      );
    }

    final generic = usableDetections.toList()
      ..sort((a, b) {
        final area = b.area.compareTo(a.area);
        return area != 0 ? area : b.confidence.compareTo(a.confidence);
      });
    if (generic.isEmpty) return null;
    final detection = generic.first;
    final label = detection.label.toLowerCase();
    return _withCooldown(
      AssistDecision(
        'class:$label',
        phrases.render(
          'class_detected',
          languageCode,
          values: {
            'label': phrases.className(label, 'en'),
            'label_ar': phrases.className(label, 'ar'),
          },
        ),
        100,
      ),
      currentTime,
    );
  }

  Future<void> announce(
    AssistDecision decision, {
    required SpeechService speech,
    required String languageCode,
  }) async {
    await HapticFeedback.selectionClick();
    await speech.speak(decision.text, languageCode);
  }

  AssistDecision? _withCooldown(AssistDecision decision, DateTime now) {
    final previous = _lastAnnounced[decision.eventKey];
    if (previous != null && now.difference(previous) < cooldown) return null;
    _lastAnnounced[decision.eventKey] = now;
    return decision;
  }

  int _navigationPriority(String label) => switch (label.toLowerCase()) {
    'stairs' || 'curb' || 'pothole' || 'open door' => 100,
    'door' || 'doorway' => 90,
    _ => 0,
  };
}
