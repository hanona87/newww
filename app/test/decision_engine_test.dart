import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/services/decision_engine.dart';

void main() {
  group('DecisionEngine', () {
    test('critical sensor alerts outrank all visual detections', () {
      final engine = DecisionEngine();
      final decision = engine.decide(
        distanceCentimeters: 25,
        detections: [
          (label: 'person', confidence: 0.99, area: 90000),
          (label: 'chair', confidence: 0.99, area: 120000),
        ],
        languageCode: 'en',
        now: DateTime.utc(2026),
      );

      expect(decision?.eventKey, 'critical_obstacle');
      expect(decision?.priority, 500);
      expect(decision?.text, 'Critical obstacle nearby.');
    });

    test('warning sensor outranks identity and uses a separate threshold', () {
      final decision = DecisionEngine().decide(
        distanceCentimeters: 45,
        detections: const [],
        identities: [
          (
            label: 'person',
            entityId: 'mom',
            kind: 'person',
            nameEn: 'Mom',
            nameAr: 'أمي',
            similarity: 0.99,
          ),
        ],
        languageCode: 'ar',
        now: DateTime.utc(2026),
      );

      expect(decision?.eventKey, 'obstacle_warning');
      expect(decision?.text, 'يوجد عائق قريب.');
    });

    test(
      'navigation hazard outranks person and repeated speech is debounced',
      () {
        final engine = DecisionEngine();
        final time = DateTime.utc(2026);
        final detections = [
          (label: 'person', confidence: 0.99, area: 90000.0),
          (label: 'stairs', confidence: 0.40, area: 20000.0),
        ];

        final first = engine.decide(
          distanceCentimeters: null,
          detections: detections,
          languageCode: 'ar',
          now: time,
        );
        final repeated = engine.decide(
          distanceCentimeters: null,
          detections: detections,
          languageCode: 'ar',
          now: time.add(const Duration(seconds: 1)),
        );

        expect(first?.text, 'سلالم أمامك.');
        expect(first?.priority, 350);
        expect(repeated, isNull);
      },
    );

    test('person identity outranks generic detections, but low scores do not name it', () {
      final engine = DecisionEngine();
      final detections = [
        (label: 'person', confidence: 0.9, area: 50000.0),
        (label: 'chair', confidence: 0.8, area: 10000.0),
      ];
      final identity = (
        label: 'person',
        entityId: 'mom',
        kind: 'person',
        nameEn: 'Mom',
        nameAr: 'أمي',
        similarity: 0.9,
      );

      final recognized = engine.decide(
        distanceCentimeters: null,
        detections: detections,
        identities: [identity],
        languageCode: 'en',
      );
      final generic = engine.decide(
        distanceCentimeters: null,
        detections: detections,
        identities: [
          (
            label: 'person',
            entityId: 'mom',
            kind: 'person',
            nameEn: 'Mom',
            nameAr: 'أمي',
            similarity: 0.2,
          ),
        ],
        languageCode: 'en',
      );

      expect(recognized?.text, 'This is Mom.');
      expect(generic?.text, 'person ahead.');
    });
  });
}
