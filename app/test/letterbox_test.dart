import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/ai/letterbox.dart';

void main() {
  const contract = LetterboxContract(
    imageSize: 640,
    stride: 32,
    padValue: 114,
    scaleup: true,
    center: true,
    colorOrder: 'RGB',
    normalizeToUnitRange: true,
  );

  test('matches Colab square letterbox gain and centered padding', () {
    final transform = LetterboxTransform.forImage(1280, 720, contract);

    expect(transform.gain, 0.5);
    expect(transform.resizedWidth, 640);
    expect(transform.resizedHeight, 360);
    expect(transform.padLeft, 0);
    expect(transform.padTop, 140);
  });

  test('remaps boxes to source coordinates and clips to the image', () {
    final transform = LetterboxTransform.forImage(1280, 720, contract);
    final source = transform.toSourceBox(
      left: -20,
      top: 140,
      right: 320,
      bottom: 320,
      sourceWidth: 1280,
      sourceHeight: 720,
    );

    expect(source.left, 0);
    expect(source.top, 0);
    expect(source.right, 640);
    expect(source.bottom, 360);
  });

  test('rejects a contract that would diverge from the fixed Colab input', () {
    expect(
      () => LetterboxContract.fromJson({
        'imgsz': 640,
        'stride': 32,
        'pad_value': 114,
        'scaleup': true,
        'auto': true,
        'center': true,
        'color_order': 'RGB',
        'normalize': 'uint8 to float32 / 255',
      }),
      throwsFormatException,
    );
  });
}
