import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/services/non_max_suppression.dart';

void main() {
  NmsBox box({
    required int classId,
    required double confidence,
    double left = 0,
    double top = 0,
    double right = 10,
    double bottom = 10,
  }) => NmsBox(
    classId: classId,
    confidence: confidence,
    left: left,
    top: top,
    right: right,
    bottom: bottom,
  );

  group('intersectionOverUnion', () {
    test('is 1 for identical boxes and 0 for disjoint boxes', () {
      expect(
        intersectionOverUnion(box(classId: 0, confidence: 1), box(classId: 0, confidence: 1)),
        1,
      );
      expect(
        intersectionOverUnion(
          box(classId: 0, confidence: 1, left: 0, right: 10),
          box(classId: 0, confidence: 1, left: 20, right: 30),
        ),
        0,
      );
    });

    test('computes partial overlap', () {
      final a = box(classId: 0, confidence: 1, left: 0, right: 10);
      final b = box(classId: 0, confidence: 1, left: 5, right: 15);
      expect(intersectionOverUnion(a, b), closeTo(1 / 3, 1e-9));
    });

    test('returns 0 for degenerate zero-area boxes', () {
      expect(
        intersectionOverUnion(
          box(classId: 0, confidence: 1, right: 0, bottom: 0),
          box(classId: 0, confidence: 1, right: 0, bottom: 0),
        ),
        0,
      );
    });
  });

  group('nonMaxSuppression', () {
    test('keeps the most confident of two heavily overlapping boxes', () {
      final kept = nonMaxSuppression([
        box(classId: 0, confidence: 0.9),
        box(classId: 0, confidence: 0.8, left: 1, top: 1, right: 11, bottom: 11),
      ], iouThreshold: 0.5, maxDetections: 10);
      expect(kept, hasLength(1));
      expect(kept.single.confidence, 0.9);
    });

    test('keeps both boxes when overlap is below the threshold', () {
      final kept = nonMaxSuppression([
        box(classId: 0, confidence: 0.9),
        box(classId: 0, confidence: 0.8, bottom: 40),
      ], iouThreshold: 0.5, maxDetections: 10);
      expect(kept, hasLength(2));
    });

    test('never suppresses across classes', () {
      final kept = nonMaxSuppression([
        box(classId: 0, confidence: 0.9),
        box(classId: 1, confidence: 0.8),
      ], iouThreshold: 0.1, maxDetections: 10);
      expect(kept, hasLength(2));
      expect(kept.map((candidate) => candidate.classId).toSet(), {0, 1});
    });

    test('returns empty for empty input', () {
      expect(
        nonMaxSuppression(const [], iouThreshold: 0.5, maxDetections: 10),
        isEmpty,
      );
    });

    test('caps the result at maxDetections, highest confidence first', () {
      final kept = nonMaxSuppression([
        box(classId: 0, confidence: 0.9, right: 1, bottom: 1),
        box(classId: 1, confidence: 0.7, left: 10, right: 11, bottom: 1),
        box(classId: 2, confidence: 0.5, left: 20, right: 21, bottom: 1),
      ], iouThreshold: 0.5, maxDetections: 2);
      expect(kept, hasLength(2));
      expect(kept.first.confidence, 0.9);
      expect(kept.last.confidence, 0.7);
    });
  });
}
