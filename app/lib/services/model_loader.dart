import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';
import 'package:image/image.dart' as img;

import '../ai/letterbox.dart';
import '../data/gallery_repository.dart';
import 'ai_artifact_importer.dart';
import 'non_max_suppression.dart';

class Detection {
  const Detection({
    required this.label,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String label;
  final double confidence;
  final double left;
  final double top;
  final double right;
  final double bottom;
}

class LoadedDetector {
  LoadedDetector({
    required this.interpreter,
    required this.classNames,
    required this.contract,
    required this.layout,
    required this.confidenceThreshold,
    required this.nmsIou,
    required this.maxDetections,
  }) : _input = interpreter.getInputTensors().single,
       _output = interpreter.getOutputTensors().single {
    final inputSize = contract.imageSize;
    if (_input.type != TensorType.float32) {
      throw StateError('Only float32 detector inputs are supported.');
    }
    final isNhwc =
        _input.shape.length == 4 &&
        _input.shape.first == 1 &&
        _input.shape[1] == inputSize &&
        _input.shape[2] == inputSize &&
        _input.shape[3] == 3;
    final isNchw =
        _input.shape.length == 4 &&
        _input.shape.first == 1 &&
        _input.shape[1] == 3 &&
        _input.shape[2] == inputSize &&
        _input.shape[3] == inputSize;
    if (!isNhwc && !isNchw) {
      throw StateError(
        'Expected NCHW [1,3,$inputSize,$inputSize] or NHWC [1,$inputSize,$inputSize,3]; got ${_input.shape}.',
      );
    }
    if (_output.shape.length != 3 || _output.shape.first != 1) {
      throw StateError(
        'Expected one batched raw detector output; got ${_output.shape}.',
      );
    }
  }

  final Interpreter interpreter;
  final List<String> classNames;
  final LetterboxContract contract;
  final String layout;
  final double confidenceThreshold;
  final double nmsIou;
  final int maxDetections;
  final Tensor _input;
  final Tensor _output;

  List<Detection> detect(
    Uint8List encodedImage, {
    void Function(int width, int height)? onImageSize,
  }) {
    final decoded = img.decodeImage(encodedImage);
    if (decoded == null) {
      throw const FormatException('Image bytes could not be decoded.');
    }
    onImageSize?.call(decoded.width, decoded.height);
    final inputSize = contract.imageSize;
    final transform = LetterboxTransform.forImage(
      decoded.width,
      decoded.height,
      contract,
    );
    final resized = img.copyResize(
      decoded,
      width: transform.resizedWidth,
      height: transform.resizedHeight,
      interpolation: img.Interpolation.linear,
    );
    final canvas = img.Image(width: inputSize, height: inputSize);
    img.fill(
      canvas,
      color: img.ColorRgb8(
        contract.padValue,
        contract.padValue,
        contract.padValue,
      ),
    );
    img.compositeImage(
      canvas,
      resized,
      dstX: transform.padLeft,
      dstY: transform.padTop,
    );

    final inputValues = _toModelInput(canvas, layout, contract);
    final input = _reshape(inputValues, _input.shape);
    final output = _zeros(_output.shape);
    interpreter.run(input, output);
    final outputValues = _flatten(output);

    final outputHeight = _output.shape[1];
    final outputWidth = _output.shape[2];
    final attributes = 4 + classNames.length;
    final channelMajor = outputHeight == attributes;
    final candidateMajor = outputWidth == attributes;
    if (channelMajor == candidateMajor) {
      throw StateError(
        'Output shape ${_output.shape} does not match ${classNames.length} classes.',
      );
    }
    final candidateCount = channelMajor ? outputWidth : outputHeight;
    double valueAt(int candidate, int attribute) => channelMajor
        ? outputValues[attribute * candidateCount + candidate]
        : outputValues[candidate * attributes + attribute];

    final candidates = <NmsBox>[];
    for (var index = 0; index < candidateCount; index++) {
      var classId = 0;
      var confidence = valueAt(index, 4);
      for (var classIndex = 1; classIndex < classNames.length; classIndex++) {
        final score = valueAt(index, 4 + classIndex);
        if (score > confidence) {
          classId = classIndex;
          confidence = score;
        }
      }
      if (!confidence.isFinite || confidence < confidenceThreshold) continue;

      final centerX = valueAt(index, 0);
      final centerY = valueAt(index, 1);
      final boxWidth = valueAt(index, 2);
      final boxHeight = valueAt(index, 3);
      if (![centerX, centerY, boxWidth, boxHeight].every((v) => v.isFinite) ||
          boxWidth <= 0 ||
          boxHeight <= 0) {
        continue;
      }
      final sourceBox = transform.toSourceBox(
        left: centerX - boxWidth / 2,
        top: centerY - boxHeight / 2,
        right: centerX + boxWidth / 2,
        bottom: centerY + boxHeight / 2,
        sourceWidth: decoded.width,
        sourceHeight: decoded.height,
      );
      candidates.add(
        NmsBox(
          classId: classId,
          confidence: confidence,
          left: sourceBox.left,
          top: sourceBox.top,
          right: sourceBox.right,
          bottom: sourceBox.bottom,
        ),
      );
    }
    return nonMaxSuppression(
          candidates,
          iouThreshold: nmsIou,
          maxDetections: maxDetections,
        )
        .map(
          (candidate) => Detection(
            label: classNames[candidate.classId],
            confidence: candidate.confidence,
            left: candidate.left,
            top: candidate.top,
            right: candidate.right,
            bottom: candidate.bottom,
          ),
        )
        .toList(growable: false);
  }

  void close() => interpreter.close();

  Float32List _toModelInput(
    img.Image image,
    String tensorLayout,
    LetterboxContract contract,
  ) {
    final inputSize = contract.imageSize;
    final values = Float32List(inputSize * inputSize * 3);
    for (var y = 0; y < inputSize; y++) {
      for (var x = 0; x < inputSize; x++) {
        final pixel = image.getPixel(x, y);
        final divisor = contract.normalizeToUnitRange ? 255.0 : 1.0;
        final channels = [
          pixel.r / divisor,
          pixel.g / divisor,
          pixel.b / divisor,
        ];
        for (var channel = 0; channel < 3; channel++) {
          final index = tensorLayout == 'NHWC'
              ? ((y * inputSize + x) * 3) + channel
              : (channel * inputSize * inputSize) + (y * inputSize) + x;
          values[index] = channels[channel];
        }
      }
    }
    return values;
  }

  List<dynamic> _reshape(Float32List values, List<int> shape) {
    if (shape.length == 1) return values.toList(growable: false);
    final itemSize = shape.skip(1).fold<int>(1, (a, b) => a * b);
    return List.generate(
      shape.first,
      (index) => _reshape(
        Float32List.sublistView(
          values,
          index * itemSize,
          (index + 1) * itemSize,
        ),
        shape.skip(1).toList(),
      ),
      growable: false,
    );
  }

  List<dynamic> _zeros(List<int> shape) {
    if (shape.length == 1) return List<double>.filled(shape.first, 0);
    return List.generate(
      shape.first,
      (_) => _zeros(shape.skip(1).toList()),
      growable: false,
    );
  }

  List<double> _flatten(Object value) {
    if (value is num) return [value.toDouble()];
    if (value is Iterable) {
      return value
          .expand<double>((item) => _flatten(item))
          .toList(growable: false);
    }
    throw FormatException(
      'Unexpected LiteRT output value: ${value.runtimeType}',
    );
  }
}

class ModelLoader {
  static const manifestAsset = 'assets/models/model_manifest.json';

  ModelLoader({this.repository});

  final GalleryRepository? repository;

  Future<LoadedDetector> load() async {
    final storedArtifact = await repository?.loadArtifact();
    late final Map<String, dynamic> decoded;
    late final Uint8List bytes;
    if (storedArtifact != null) {
      final parsed = jsonDecode(storedArtifact.manifestJson);
      if (parsed is! Map<String, dynamic>) {
        throw const FormatException(
          'Imported model manifest is not a JSON object.',
        );
      }
      decoded = parsed;
      bytes = storedArtifact.modelBytes;
    } else {
      final manifestText = await _loadBundledManifest();
      final parsed = jsonDecode(manifestText);
      if (parsed is! Map<String, dynamic>) {
        throw const FormatException(
          'Bundled model manifest is not a JSON object.',
        );
      }
      decoded = parsed;
      final asset = decoded['model_asset'];
      if (asset is! String || asset.isEmpty) {
        throw const FormatException(
          'Bundled model manifest has no model asset path.',
        );
      }
      final assetData = await rootBundle.load(asset);
      bytes = assetData.buffer.asUint8List(
        assetData.offsetInBytes,
        assetData.lengthInBytes,
      );
    }
    if (decoded['status'] != 'ready') {
      throw const FormatException('The local detector manifest is not ready.');
    }
    final expectedHash = decoded['sha256'];
    final classNames = decoded['class_names'];
    final inputSize = decoded['input_size'];
    final layout = decoded['layout'];
    final rawContract = decoded['letterbox_contract'];
    if (expectedHash is! String ||
        classNames is! List ||
        classNames.isEmpty ||
        classNames.any((name) => name is! String) ||
        inputSize is! int ||
        layout is! String ||
        !{'NHWC', 'NCHW'}.contains(layout) ||
        rawContract is! Map<String, dynamic>) {
      throw const FormatException(
        'The local detector manifest is incomplete or invalid.',
      );
    }
    final contract = LetterboxContract.fromJson(rawContract);
    if (contract.imageSize != inputSize) {
      throw const FormatException(
        'Model input and letterbox sizes do not match.',
      );
    }
    final confidenceThreshold =
        (decoded['confidence_threshold'] as num?)?.toDouble() ?? 0.35;
    final nmsIou = (decoded['nms_iou'] as num?)?.toDouble() ?? 0.45;
    final maxDetections = decoded['max_detections'] as int? ?? 20;
    if (confidenceThreshold < 0 ||
        confidenceThreshold > 1 ||
        nmsIou < 0 ||
        nmsIou > 1 ||
        maxDetections < 1 ||
        maxDetections > 300) {
      throw const FormatException(
        'Confidence and NMS thresholds must be between 0 and 1.',
      );
    }
    final actualHash = sha256.convert(bytes).toString();
    if (actualHash != expectedHash) {
      throw StateError('Detector SHA-256 does not match its manifest.');
    }
    if (kIsWeb) await initializeWeb();
    final interpreter = await Interpreter.fromBytes(bytes);
    try {
      return LoadedDetector(
        interpreter: interpreter,
        classNames: classNames.cast<String>(),
        contract: contract,
        layout: layout,
        confidenceThreshold: confidenceThreshold,
        nmsIou: nmsIou,
        maxDetections: maxDetections,
      );
    } on Object {
      interpreter.close();
      rethrow;
    }
  }

  Future<bool> hasManifest() async {
    if (await repository?.loadArtifact() != null) return true;
    try {
      await rootBundle.loadString(manifestAsset);
      return true;
    } on FlutterError {
      return false;
    }
  }

  Future<String?> modelVersion() async {
    final artifact = await repository?.loadArtifact();
    if (artifact != null) {
      final decoded = jsonDecode(artifact.manifestJson);
      return decoded is Map<String, dynamic>
          ? decoded['source_model_version'] as String?
          : null;
    }
    try {
      final decoded = jsonDecode(await rootBundle.loadString(manifestAsset));
      return decoded is Map<String, dynamic>
          ? decoded['source_model_version'] as String?
          : null;
    } on FlutterError {
      return null;
    }
  }

  Future<bool> importColabZip({bool replace = false}) async {
    final targetRepository = repository;
    if (targetRepository == null) {
      throw StateError('Artifact import requires a local repository.');
    }
    if (!replace && await targetRepository.loadArtifact() != null) {
      throw StateError(
        'A local detector already exists; explicitly confirm replacement first.',
      );
    }
    final selectedFiles = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (selectedFiles.isEmpty) return false;
    final selectedFile = selectedFiles.single;
    final fileLength = await selectedFile.length();
    if (fileLength == null ||
        fileLength <= 0 ||
        fileLength > AiArtifactImporter.maxZipBytes) {
      throw StateError(
        'Selected ZIP is empty or exceeds the 128 MiB import limit.',
      );
    }
    final bytes = await selectedFile.readAsBytes();
    final artifact = AiArtifactImporter.validate(bytes);
    await targetRepository.saveArtifact(artifact);
    return true;
  }

  Future<String> _loadBundledManifest() async {
    try {
      return await rootBundle.loadString(manifestAsset);
    } on FlutterError {
      throw StateError(
        'No verified detector is installed. Import a parity-verified Colab ZIP.',
      );
    }
  }
}
