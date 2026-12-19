import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/services/ai_artifact_importer.dart';

void main() {
  test('imports only hash-verified parity-passing TFLite packages', () {
    final modelBytes = Uint8List.fromList([1, 2, 3, 4]);
    final configs = {
      AiArtifactImporter.classPath: utf8.encode(
        jsonEncode([
          {
            'class_id': 0,
            'name': 'person',
            'name_en': 'person',
            'name_ar': 'شخص',
          },
        ]),
      ),
      AiArtifactImporter.decisionPath: utf8.encode(
        jsonEncode({'confidence_min': 0.35}),
      ),
      AiArtifactImporter.letterboxPath: utf8.encode(
        jsonEncode({
          'imgsz': 640,
          'stride': 32,
          'pad_value': 114,
          'scaleup': true,
          'auto': false,
          'center': true,
          'color_order': 'RGB',
          'normalize': 'convert uint8 to float32 and divide by 255',
          'nms': {'app_iou_threshold': 0.45},
        }),
      ),
      AiArtifactImporter.phrasesPath: utf8.encode(
        jsonEncode({
          'events': {
            'system_ready': {'en': 'Ready.', 'ar': 'جاهز.'},
          },
        }),
      ),
    };
    final manifest = {
      'model_version_id': 'verified-test',
      'model_files': [
        {
          'archive_path': AiArtifactImporter.modelPath,
          'sha256': sha256.convert(modelBytes).toString(),
        },
      ],
      'files': [
        for (final entry in configs.entries)
          {
            'archive_path': entry.key,
            'sha256': sha256.convert(entry.value).toString(),
          },
      ],
      'export_parity': {
        'tflite': {
          'status': 'PASS',
          'layout': 'NHWC',
          'runtime_metadata': {
            'inputs': [
              {
                'shape': [1, 640, 640, 3],
                'dtype': 'float32',
              },
            ],
          },
        },
      },
    };
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'package_manifest.json',
          utf8.encode(jsonEncode(manifest)),
        ),
      )
      ..addFile(ArchiveFile.bytes(AiArtifactImporter.modelPath, modelBytes));
    for (final entry in configs.entries) {
      archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
    }

    final artifact = AiArtifactImporter.validate(
      Uint8List.fromList(ZipEncoder().encode(archive)),
    );
    final appManifest =
        jsonDecode(artifact.manifestJson) as Map<String, dynamic>;
    expect(artifact.modelBytes, modelBytes);
    expect(appManifest['class_names'], ['person']);
    expect(appManifest['letterbox_contract']['pad_value'], 114);
    expect(appManifest['phrases']['events']['system_ready']['ar'], 'جاهز.');
  });

  test('rejects packages without independent parity', () {
    expect(
      () => AiArtifactImporter.validate(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });
}
