import 'dart:typed_data';

enum GalleryKind {
  person,
  object;

  static GalleryKind parse(String value) => switch (value) {
    'person' => GalleryKind.person,
    'object' => GalleryKind.object,
    _ => throw FormatException('Unknown gallery kind: $value'),
  };
}

class GalleryEntry {
  const GalleryEntry({
    required this.id,
    required this.nameEn,
    required this.nameAr,
    required this.kind,
    required this.photos,
    required this.createdAt,
    required this.consentAt,
  });

  final String id;
  final String nameEn;
  final String nameAr;
  final GalleryKind kind;
  final List<Uint8List> photos;
  final DateTime createdAt;
  final DateTime? consentAt;

  String nameFor(String languageCode) => languageCode == 'ar' ? nameAr : nameEn;
}

/// Canonical activity-log categories surfaced in the Activity/History view.
///
/// Persisted as the `event_type` column. Legacy or non-category rows (for
/// example a `test_run` marker) parse to `null` instead of throwing so old
/// databases stay readable.
enum EventCategory {
  objectDetected('object_detected'),
  obstacleWarning('obstacle_warning'),
  personRecognized('person_recognized'),
  objectRecognized('object_recognized'),
  cameraDisconnected('camera_disconnected'),
  bluetoothDisconnected('bluetooth_disconnected'),
  sensorUnavailable('sensor_unavailable'),
  aiError('ai_error');

  const EventCategory(this.wireValue);

  final String wireValue;

  static EventCategory? tryParse(String value) {
    for (final category in EventCategory.values) {
      if (category.wireValue == value) return category;
    }
    return null;
  }
}

class EventLogRecord {
  const EventLogRecord({
    required this.id,
    required this.timestamp,
    required this.eventType,
    required this.source,
    this.label,
    this.score,
    this.distanceCm,
    this.status,
    this.detail,
  });

  /// Builds an activity row for one of the canonical [EventCategory] values.
  factory EventLogRecord.activity({
    required EventCategory category,
    required String source,
    DateTime? timestamp,
    String? label,
    double? score,
    double? distanceCm,
    String? status,
    String? detail,
  }) => EventLogRecord(
    id: null,
    timestamp: timestamp ?? DateTime.now(),
    eventType: category.wireValue,
    source: source,
    label: label,
    score: score,
    distanceCm: distanceCm,
    status: status,
    detail: detail,
  );

  final int? id;
  final DateTime timestamp;
  final String eventType;
  final String source;
  final String? label;
  final double? score;
  final double? distanceCm;
  final String? status;
  final String? detail;

  EventCategory? get category => EventCategory.tryParse(eventType);
}

class TestRunRecord {
  const TestRunRecord({
    required this.id,
    required this.startedAt,
    required this.completedAt,
    required this.total,
    required this.correct,
    required this.modelVersion,
    required this.reportJson,
  });

  final String id;
  final DateTime startedAt;
  final DateTime completedAt;
  final int total;
  final int correct;
  final String? modelVersion;
  final String reportJson;

  double get accuracy => total == 0 ? 0 : correct / total;
}

class GalleryEmbedding {
  const GalleryEmbedding({
    required this.id,
    required this.entityId,
    required this.vector,
    required this.modelId,
    required this.createdAt,
  });

  final String id;
  final String entityId;
  final List<double> vector;
  final String modelId;
  final DateTime createdAt;
}

class InstalledArtifact {
  const InstalledArtifact({
    required this.modelBytes,
    required this.manifestJson,
    required this.importedAt,
  });

  final Uint8List modelBytes;
  final String manifestJson;
  final DateTime importedAt;
}
