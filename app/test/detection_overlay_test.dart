import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:visionassist/features/recognition/detection/detection_overlay.dart';

void main() {
  group('mapSourceRectToPreview', () {
    test('maps identically when source and preview share size', () {
      final rect = mapSourceRectToPreview(
        sourceRect: const Rect.fromLTRB(10, 20, 30, 40),
        sourceSize: const Size(100, 100),
        previewSize: const Size(100, 100),
        cover: false,
      );
      expect(rect, const Rect.fromLTRB(10, 20, 30, 40));
    });

    test('letterboxes a square source inside a wide preview', () {
      final rect = mapSourceRectToPreview(
        sourceRect: const Rect.fromLTRB(0, 0, 100, 100),
        sourceSize: const Size(100, 100),
        previewSize: const Size(200, 100),
        cover: false,
      );
      expect(rect, const Rect.fromLTRB(50, 0, 150, 100));
    });

    test('pillarboxes a wide source inside a square preview', () {
      final rect = mapSourceRectToPreview(
        sourceRect: const Rect.fromLTRB(0, 0, 200, 100),
        sourceSize: const Size(200, 100),
        previewSize: const Size(100, 100),
        cover: false,
      );
      expect(rect, const Rect.fromLTRB(0, 25, 100, 75));
    });

    test('crops overflow when covering a square preview with a wide source', () {
      final rect = mapSourceRectToPreview(
        sourceRect: const Rect.fromLTRB(50, 0, 150, 100),
        sourceSize: const Size(200, 100),
        previewSize: const Size(100, 100),
        cover: true,
      );
      expect(rect, const Rect.fromLTRB(0, 0, 100, 100));
    });

    test('mirrors horizontally for front cameras', () {
      final rect = mapSourceRectToPreview(
        sourceRect: const Rect.fromLTRB(0, 25, 25, 75),
        sourceSize: const Size(100, 100),
        previewSize: const Size(100, 100),
        mirrored: true,
        cover: false,
      );
      expect(rect, const Rect.fromLTRB(75, 25, 100, 75));
    });

    test('rotates a quarter turn clockwise', () {
      final rect = mapSourceRectToPreview(
        sourceRect: const Rect.fromLTRB(0, 0, 50, 100),
        sourceSize: const Size(100, 100),
        previewSize: const Size(100, 100),
        rotationQuarters: 1,
        cover: false,
      );
      expect(rect, const Rect.fromLTRB(0, 0, 100, 50));
    });

    test('rejects a non-positive source size', () {
      expect(
        () => mapSourceRectToPreview(
          sourceRect: Rect.zero,
          sourceSize: Size.zero,
          previewSize: const Size(10, 10),
        ),
        throwsArgumentError,
      );
    });
  });
}
