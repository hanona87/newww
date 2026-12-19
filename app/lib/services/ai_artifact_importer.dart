import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import '../ai/letterbox.dart';
import '../models/gallery_entry.dart';

class AiArtifactImporter {
  static const modelPath = 'models/yolo/best.tflite';
  static const classPath = 'configs/classes.json';
  static const decisionPath = 'configs/decision_engine.json';
  static const letterboxPath = 'configs/letterbox_contract.json';
  static const phrasesPath = 'configs/phrases_ar_en.json';
  static const maxZipBytes = 128 * 1024 * 1024;
  static const maxExpandedBytes = 512 * 1024 * 1024;
  static const maxModelBytes = 128 * 1024 * 1024;

  static InstalledArtifact validate(Uint8List zipBytes) {
    if (zipBytes.isEmpty || zipBytes.length > maxZipBytes) {
      throw const FormatException(
        'AI package ZIP is empty or exceeds 128 MiB.',
      );
    }
    final decoded = ZipDecoder().decodeBytes(
      zipBytes,
      verify: true,
      throwOnError: true,
    );
    if (decoded.files.length > 20000 ||
        decoded.files.fold<int>(0, (sum, file) => sum + file.size) >
            maxExpandedBytes) {
      throw const FormatException(
        'AI package contains too many or oversized files.',
      );
    }
    final files = <String, ArchiveFile>{};
    for (final file in decoded.files.where((file) => file.isFile)) {
      if (files.containsKey(file.name)) {
        throw FormatException(
          'AI package contains a duplicate path: ${file.name}',
        );
      }
      files[file.name] = file;
    }
    Uint8List bytesFor(String name) {
      final file = files[name];
      if (file == null) throw FormatException('AI package is missing $name.');
      return file.content;
    }

    Map<String, dynamic> jsonFor(String name) {
      final decodedJson = jsonDecode(utf8.decode(bytesFor(name)));
      if (decodedJson is! Map<String, dynamic>) {
        throw FormatException('$name must contain a JSON object.');
      }
      return decodedJson;
    }

    final package = jsonFor('package_manifest.json');
    final modelRecords = package['model_files'];
    if (modelRecords is! List) {
      throw const FormatException(
        'package_manifest.json has no model_files list.',
      );
    }
    final models = modelRecords.whereType<Map<String, dynamic>>().where(
      (record) => record['archive_path'] == modelPath,
    );
    if (models.length != 1) {
      final containsOnnx = modelRecords.whereType<Map<String, dynamic>>().any(
        (record) => (record['archive_path'] as String? ?? '').endsWith('.onnx'),
      );
      if (containsOnnx) {
        throw const FormatException(
          'This cross-platform build requires a parity-verified TFLite model; the ONNX-only package needs a mobile backend.',
        );
      }
      throw const FormatException(
        'Package must list exactly one best.tflite model.',
      );
    }
    final model = bytesFor(modelPath);
    if (model.isEmpty || model.length > maxModelBytes) {
      throw const FormatException('TFLite model is empty or exceeds 128 MiB.');
    }
    final modelRecord = models.single;
    final modelHash = modelRecord['sha256'];
    if (modelHash is! String || sha256.convert(model).toString() != modelHash) {
      throw const FormatException(
        'TFLite model SHA-256 does not match the package manifest.',
      );
    }

    final allFileRecords = package['files'];
    if (allFileRecords is! List) {
      throw const FormatException(
        'Package has no hash manifest for configuration files.',
      );
    }
    final hashes = <String, String>{};
    for (final record in allFileRecords.whereType<Map<String, dynamic>>()) {
      final filePath = record['archive_path'];
      final hash = record['sha256'];
      if (filePath is String && hash is String) hashes[filePath] = hash;
    }
    final configs = <String, Uint8List>{};
    for (final configPath in [
      classPath,
      decisionPath,
      letterboxPath,
      phrasesPath,
    ]) {
      final contents = bytesFor(configPath);
      if (hashes[configPath] != sha256.convert(contents).toString()) {
        throw FormatException('Missing or invalid SHA-256 for $configPath.');
      }
      configs[configPath] = contents;
    }
    final parity = (package['export_parity'] as Map?)?['tflite'];
    if (parity is! Map || parity['status'] != 'PASS') {
      throw const FormatException(
        'TFLite export must pass independent runtime parity before import.',
      );
    }
    final runtime = parity['runtime_metadata'];
    final inputs = runtime is Map ? runtime['inputs'] : null;
    if (inputs is! List || inputs.length != 1 || inputs.single is! Map) {
      throw const FormatException(
        'TFLite parity metadata must describe one input.',
      );
    }
    final input = inputs.single as Map;
    final shape = input['shape'];
    final dtype = input['dtype'];
    if (shape is! List ||
        shape.length != 4 ||
        shape[0] != 1 ||
        shape[1] is! int ||
        shape[1] != shape[2] ||
        shape[3] != 3 ||
        dtype is! String ||
        !dtype.toLowerCase().contains('float32') ||
        parity['layout'] != 'NHWC') {
      throw const FormatException(
        'Flutter requires batch-1 float32 square NHWC RGB model input.',
      );
    }

    final classesJson = jsonDecode(utf8.decode(configs[classPath]!));
    if (classesJson is! List || classesJson.isEmpty) {
      throw const FormatException(
        'Class configuration must be a non-empty list.',
      );
    }
    final classes = classesJson.whereType<Map<String, dynamic>>().toList()
      ..sort((a, b) => (a['class_id'] as int).compareTo(b['class_id'] as int));
    if (classes.length != classesJson.length ||
        classes.asMap().entries.any(
          (entry) => entry.value['class_id'] != entry.key,
        )) {
      throw const FormatException(
        'Class IDs must be contiguous and start at zero.',
      );
    }
    final classNames = <String>[];
    final classNamesAr = <String>[];
    for (final entry in classes) {
      final nameEn = entry['name_en'] ?? entry['name'];
      final nameAr = entry['name_ar'];
      if (nameEn is! String ||
          nameEn.trim().isEmpty ||
          nameAr is! String ||
          nameAr.trim().isEmpty) {
        throw const FormatException(
          'Every class needs English and Arabic names.',
        );
      }
      classNames.add(nameEn);
      classNamesAr.add(nameAr);
    }

    final decision = jsonDecode(utf8.decode(configs[decisionPath]!));
    final letterbox = jsonDecode(utf8.decode(configs[letterboxPath]!));
    final phrases = jsonDecode(utf8.decode(configs[phrasesPath]!));
    if (decision is! Map<String, dynamic> ||
        letterbox is! Map<String, dynamic> ||
        phrases is! Map<String, dynamic>) {
      throw const FormatException(
        'AI configuration files have invalid JSON shapes.',
      );
    }
    final contract = LetterboxContract.fromJson(letterbox);
    final size = shape[1] as int;
    if (contract.imageSize != size || contract.imageSize != 640) {
      throw const FormatException(
        'Imported letterbox size must match a 640×640 TFLite input.',
      );
    }
    final confidence = decision['confidence_min'];
    final maxDetections = decision['max_detections'] ?? 20;
    final nms = letterbox['nms'];
    final nmsIou = nms is Map ? nms['app_iou_threshold'] : null;
    if (confidence is! num ||
        confidence < 0 ||
        confidence > 1 ||
        maxDetections is! int ||
        maxDetections < 1 ||
        maxDetections > 300 ||
        nmsIou is! num ||
        nmsIou < 0 ||
        nmsIou > 1) {
      throw const FormatException('Confidence and NMS thresholds are invalid.');
    }
    final phraseEvents = phrases['events'];
    if (phraseEvents is! Map<String, dynamic>) {
      throw const FormatException('Phrase config needs an events map.');
    }
    for (final entry in phraseEvents.entries) {
      final translations = entry.value;
      if (translations is! Map<String, dynamic> ||
          translations['en'] is! String ||
          translations['ar'] is! String) {
        throw FormatException(
          'Phrase translations are invalid for ${entry.key}.',
        );
      }
    }
    phraseEvents.putIfAbsent(
      'class_detected',
      () => {'en': '{label} ahead.', 'ar': '{label_ar} أمامك.'},
    );
    final classesByName = <String, Map<String, String>>{
      for (final entry in classes)
        classNames[classes.indexOf(entry)].toLowerCase(): {
          'en': classNames[classes.indexOf(entry)],
          'ar': classNamesAr[classes.indexOf(entry)],
        },
    };

    final appManifest = {
      'schema_version': 2,
      'status': 'ready',
      'sha256': modelHash,
      'input_size': size,
      'layout': 'NHWC',
      'class_names': classNames,
      'class_names_ar': classNamesAr,
      'confidence_threshold': confidence.toDouble(),
      'nms_iou': nmsIou.toDouble(),
      'max_detections': maxDetections,
      'letterbox_contract': letterbox,
      'phrases': {'events': phraseEvents, 'classes': classesByName},
      'source_model_version': package['model_version_id'],
      'source_parity': 'PASS',
    };
    return InstalledArtifact(
      modelBytes: model,
      manifestJson: jsonEncode(appManifest),
      importedAt: DateTime.now().toUtc(),
    );
  }
}
