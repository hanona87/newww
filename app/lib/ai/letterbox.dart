class LetterboxContract {
  const LetterboxContract({
    required this.imageSize,
    required this.stride,
    required this.padValue,
    required this.scaleup,
    required this.center,
    required this.colorOrder,
    required this.normalizeToUnitRange,
  });

  final int imageSize;
  final int stride;
  final int padValue;
  final bool scaleup;
  final bool center;
  final String colorOrder;
  final bool normalizeToUnitRange;

  factory LetterboxContract.fromJson(Map<String, dynamic> json) {
    final size = json['imgsz'] ?? json['image_size'];
    final stride = json['stride'];
    final padding = json['pad_value'];
    final scaleup = json['scaleup'];
    final center = json['center'];
    final colorOrder = json['color_order'];
    final normalization = json['normalize'];
    if (size is! int ||
        stride is! int ||
        padding is! int ||
        scaleup is! bool ||
        center is! bool ||
        colorOrder != 'RGB' ||
        normalization is! String) {
      throw const FormatException(
        'Letterbox contract is missing required fields.',
      );
    }
    if (size <= 0 ||
        stride <= 0 ||
        size % stride != 0 ||
        padding < 0 ||
        padding > 255) {
      throw const FormatException(
        'Letterbox size, stride, or pad value is invalid.',
      );
    }
    final normalize = normalization.toLowerCase();
    if (!normalize.contains('float32') ||
        !(normalize.contains('/ 255') ||
            normalize.contains('divide by 255') ||
            normalize.contains('0-1'))) {
      throw const FormatException(
        'The Flutter TFLite path requires float32 input normalized to [0,1].',
      );
    }
    if (json['auto'] != false || center != true) {
      throw const FormatException(
        'The Flutter detector requires fixed square, centered letterboxing (auto=false).',
      );
    }
    return LetterboxContract(
      imageSize: size,
      stride: stride,
      padValue: padding,
      scaleup: scaleup,
      center: center,
      colorOrder: colorOrder as String,
      normalizeToUnitRange: true,
    );
  }
}

class LetterboxTransform {
  const LetterboxTransform({
    required this.gain,
    required this.padLeft,
    required this.padTop,
    required this.resizedWidth,
    required this.resizedHeight,
  });

  final double gain;
  final int padLeft;
  final int padTop;
  final int resizedWidth;
  final int resizedHeight;

  static LetterboxTransform forImage(
    int width,
    int height,
    LetterboxContract contract,
  ) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('Image dimensions must be positive.');
    }
    final size = contract.imageSize;
    var gain = (size / width < size / height ? size / width : size / height);
    if (!contract.scaleup && gain > 1) gain = 1;
    final resizedWidth = (width * gain).round();
    final resizedHeight = (height * gain).round();
    return LetterboxTransform(
      gain: gain,
      padLeft: contract.center ? (size - resizedWidth) ~/ 2 : 0,
      padTop: contract.center ? (size - resizedHeight) ~/ 2 : 0,
      resizedWidth: resizedWidth,
      resizedHeight: resizedHeight,
    );
  }

  ({double left, double top, double right, double bottom}) toSourceBox({
    required double left,
    required double top,
    required double right,
    required double bottom,
    required int sourceWidth,
    required int sourceHeight,
  }) => (
    left: ((left - padLeft) / gain).clamp(0, sourceWidth).toDouble(),
    top: ((top - padTop) / gain).clamp(0, sourceHeight).toDouble(),
    right: ((right - padLeft) / gain).clamp(0, sourceWidth).toDouble(),
    bottom: ((bottom - padTop) / gain).clamp(0, sourceHeight).toDouble(),
  );
}
