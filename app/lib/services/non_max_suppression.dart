/// Pure, dependency-free non-maximum suppression over axis-aligned boxes.
///
/// This is extracted from the detector pipeline so the suppression edge cases
/// (identical/overlapping/disjoint boxes, per-class isolation, the empty case
/// and the max-detection cap) are unit-testable without a model or a runtime.
class NmsBox {
  const NmsBox({
    required this.classId,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int classId;
  final double confidence;
  final double left;
  final double top;
  final double right;
  final double bottom;
}

/// IoU of two boxes in the same coordinate space. Degenerate (zero-area) pairs
/// return 0 rather than dividing by zero.
double intersectionOverUnion(NmsBox a, NmsBox b) {
  final left = a.left > b.left ? a.left : b.left;
  final top = a.top > b.top ? a.top : b.top;
  final right = a.right < b.right ? a.right : b.right;
  final bottom = a.bottom < b.bottom ? a.bottom : b.bottom;
  final intersection =
      (right - left).clamp(0, double.infinity) *
      (bottom - top).clamp(0, double.infinity);
  final areaA = (a.right - a.left) * (a.bottom - a.top);
  final areaB = (b.right - b.left) * (b.bottom - b.top);
  final union = areaA + areaB - intersection;
  return union > 0 ? intersection / union : 0;
}

/// Keeps the highest-confidence box per class, dropping any box whose IoU with
/// an already-kept box of the same class exceeds [iouThreshold]. Boxes of
/// different classes never suppress each other. The result is sorted by
/// confidence and capped at [maxDetections].
List<NmsBox> nonMaxSuppression(
  List<NmsBox> boxes, {
  required double iouThreshold,
  required int maxDetections,
}) {
  final kept = <NmsBox>[];
  final classIds = boxes.map((box) => box.classId).toSet();
  for (final classId in classIds) {
    final sorted = boxes.where((box) => box.classId == classId).toList()
      ..sort((a, b) => b.confidence.compareTo(a.confidence));
    final classKept = <NmsBox>[];
    for (final box in sorted) {
      if (classKept.every(
        (other) => intersectionOverUnion(box, other) <= iouThreshold,
      )) {
        classKept.add(box);
      }
    }
    kept.addAll(classKept);
  }
  kept.sort((a, b) => b.confidence.compareTo(a.confidence));
  return kept.take(maxDetections).toList(growable: false);
}
