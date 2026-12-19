import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// What produced a box, so the overlay can color-code without conflating a
/// generic YOLO detection with a confirmed enrolled-identity recognition.
enum DetectionKind { generic, person, object, obstacle }

/// A single drawable box in the *source image* pixel coordinate space.
///
/// The Live Assist page converts model [Detection]s (already mapped back to the
/// captured image) into [OverlayBox]es; the painter maps them to the widget
/// coordinate space. Keeping this independent of the detector keeps the mapping
/// unit-testable without a camera or a model.
class OverlayBox {
  const OverlayBox({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.label,
    this.confidence,
    this.kind = DetectionKind.generic,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;
  final String label;
  final double? confidence;
  final DetectionKind kind;
}

/// Maps a rectangle from source-image space to preview-widget space.
///
/// The mapping is done in normalized [0,1] space so it is resolution
/// independent, then scaled into the preview:
///
/// 1. Normalize the four corners against [sourceSize].
/// 2. Optionally rotate by [rotationQuarters] × 90° clockwise.
/// 3. Optionally mirror horizontally (`u -> 1 - u`) for front cameras.
/// 4. Fit the rotated frame into [previewSize] using [cover] (cover = true) or
///    contain (cover = false), centering the remainder.
///
/// The caller supplies the rotation and mirroring that match the *specific*
/// platform preview. Those values must be verified on a physical device; the
/// default `0` / `false` matches an already-upright, non-mirrored preview.
Rect mapSourceRectToPreview({
  required Rect sourceRect,
  required Size sourceSize,
  required Size previewSize,
  int rotationQuarters = 0,
  bool mirrored = false,
  bool cover = true,
}) {
  if (sourceSize.width <= 0 || sourceSize.height <= 0) {
    throw ArgumentError('Source size must be positive.');
  }
  final quarters = rotationQuarters % 4;
  final odd = quarters.isOdd;

  // Effective frame dimensions after rotation.
  final frameWidth = odd ? sourceSize.height : sourceSize.width;
  final frameHeight = odd ? sourceSize.width : sourceSize.height;
  final scale = cover
      ? math.max(previewSize.width / frameWidth, previewSize.height / frameHeight)
      : math.min(
          previewSize.width / frameWidth,
          previewSize.height / frameHeight,
        );
  final offsetX = (previewSize.width - frameWidth * scale) / 2;
  final offsetY = (previewSize.height - frameHeight * scale) / 2;

  Offset project(Offset corner) {
    var u = corner.dx / sourceSize.width;
    var v = corner.dy / sourceSize.height;
    switch (quarters) {
      case 1:
        final nu = 1 - v;
        v = u;
        u = nu;
      case 2:
        u = 1 - u;
        v = 1 - v;
      case 3:
        final nu = v;
        v = 1 - u;
        u = nu;
    }
    if (mirrored) u = 1 - u;
    return Offset(u * frameWidth * scale + offsetX, v * frameHeight * scale + offsetY);
  }

  final corners = [
    project(Offset(sourceRect.left, sourceRect.top)),
    project(Offset(sourceRect.right, sourceRect.top)),
    project(Offset(sourceRect.left, sourceRect.bottom)),
    project(Offset(sourceRect.right, sourceRect.bottom)),
  ];
  final left = corners.map((c) => c.dx).reduce(math.min);
  final top = corners.map((c) => c.dy).reduce(math.min);
  final right = corners.map((c) => c.dx).reduce(math.max);
  final bottom = corners.map((c) => c.dy).reduce(math.max);
  return Rect.fromLTRB(
    left.clamp(0, previewSize.width),
    top.clamp(0, previewSize.height),
    right.clamp(0, previewSize.width),
    bottom.clamp(0, previewSize.height),
  );
}

Color detectionColor(DetectionKind kind, ColorScheme scheme) => switch (kind) {
  DetectionKind.generic => scheme.primary,
  DetectionKind.person => Colors.green.shade600,
  DetectionKind.object => Colors.orange.shade700,
  DetectionKind.obstacle => scheme.error,
};

/// Paints [boxes] over a camera preview, mapping source coordinates to the
/// widget using [sourceSize]. Never relies on color alone: each box is also
/// labeled, which is announced separately by Live Assist.
class DetectionOverlayPainter extends CustomPainter {
  DetectionOverlayPainter({
    required this.boxes,
    required this.sourceSize,
    required this.colorScheme,
    this.rotationQuarters = 0,
    this.mirrored = false,
  });

  final List<OverlayBox> boxes;
  final Size sourceSize;
  final ColorScheme colorScheme;
  final int rotationQuarters;
  final bool mirrored;

  @override
  void paint(Canvas canvas, Size size) {
    if (boxes.isEmpty || sourceSize.isEmpty) return;
    for (final box in boxes) {
      final rect = mapSourceRectToPreview(
        sourceRect: Rect.fromLTRB(box.left, box.top, box.right, box.bottom),
        sourceSize: sourceSize,
        previewSize: size,
        rotationQuarters: rotationQuarters,
        mirrored: mirrored,
      );
      if (rect.width <= 0 || rect.height <= 0) continue;
      final color = detectionColor(box.kind, colorScheme);
      canvas.drawRect(
        rect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
      final label = box.confidence == null
          ? box.label
          : '${box.label} ${(box.confidence! * 100).toStringAsFixed(0)}%';
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(
            color: colorScheme.onInverseSurface,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelTop = (rect.top - painter.height).clamp(0.0, size.height);
      final background = RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left, labelTop, painter.width + 6, painter.height),
        const Radius.circular(3),
      );
      canvas.drawRRect(background, Paint()..color = color);
      painter.paint(canvas, Offset(rect.left + 3, labelTop));
    }
  }

  @override
  bool shouldRepaint(covariant DetectionOverlayPainter oldDelegate) =>
      oldDelegate.boxes != boxes ||
      oldDelegate.sourceSize != sourceSize ||
      oldDelegate.rotationQuarters != rotationQuarters ||
      oldDelegate.mirrored != mirrored;
}

/// Overlays detection boxes on top of a camera preview widget.
class DetectionOverlay extends StatelessWidget {
  const DetectionOverlay({
    required this.child,
    required this.boxes,
    required this.sourceSize,
    this.rotationQuarters = 0,
    this.mirrored = false,
    super.key,
  });

  final Widget child;
  final List<OverlayBox> boxes;
  final Size sourceSize;
  final int rotationQuarters;
  final bool mirrored;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      child,
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: DetectionOverlayPainter(
              boxes: boxes,
              sourceSize: sourceSize,
              colorScheme: Theme.of(context).colorScheme,
              rotationQuarters: rotationQuarters,
              mirrored: mirrored,
            ),
          ),
        ),
      ),
    ],
  );
}
