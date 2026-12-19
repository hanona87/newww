import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/data/gallery_repository.dart';
import 'package:visionassist/services/gallery_pack_importer.dart';

void main() {
  test(
    'imports local vectors without requiring private source photos',
    () async {
      final repository = InMemoryGalleryRepository();
      final imported = await GalleryPackImporter.importInto(
        _galleryZip(),
        repository,
        consentConfirmed: true,
      );

      expect(imported, 1);
      final entries = await repository.listEntries();
      final embeddings = await repository.listEmbeddings();
      expect(entries.single.id, 'person:caregiver-1');
      expect(entries.single.photos, isEmpty);
      expect(entries.single.consentAt, isNotNull);
      expect(embeddings.single.modelId, 'sample-embedder-v1');
      expect(embeddings.single.vector, [1.0, 0.5]);
    },
  );

  test('requires explicit consent and rejects traversal references', () {
    expect(
      () => GalleryPackImporter.validate(
        _galleryZip(),
        consentConfirmed: false,
      ),
      throwsStateError,
    );
    expect(
      () => GalleryPackImporter.validate(
        _galleryZip(embeddingFile: '../../outside.npy'),
        consentConfirmed: true,
      ),
      throwsFormatException,
    );
  });

  test('rejects vectors whose dimension differs from the index', () {
    expect(
      () => GalleryPackImporter.validate(
        _galleryZip(vector: const [1, 0, 0]),
        consentConfirmed: true,
      ),
      throwsFormatException,
    );
  });

  test('does not overwrite an existing local identity', () async {
    final repository = InMemoryGalleryRepository();
    final pack = _galleryZip();
    await GalleryPackImporter.importInto(
      pack,
      repository,
      consentConfirmed: true,
    );

    await expectLater(
      GalleryPackImporter.importInto(
        pack,
        repository,
        consentConfirmed: true,
      ),
      throwsStateError,
    );
    expect(await repository.listEntries(), hasLength(1));
    expect(await repository.listEmbeddings(), hasLength(1));
  });
}

Uint8List _galleryZip({
  List<double> vector = const [1, 0.5],
  String embeddingFile = 'caregiver.npy',
}) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        'gallery/people/gallery_index.json',
        utf8.encode(
          jsonEncode({
            'version': 2,
            'embedding_model': 'sample-embedder-v1',
            'embedding_dimension': 2,
            'metric': 'cosine',
            'entries': {
              'caregiver-1': {
                'name_en': 'Caregiver',
                'name_ar': 'مقدم الرعاية',
                'embedding_file': embeddingFile,
                'num_templates': 1,
              },
            },
          }),
        ),
      ),
    )
    ..addFile(
      ArchiveFile.bytes(
        'gallery/people/caregiver.npy',
        _npy(vector),
      ),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Uint8List _npy(List<double> values) {
  var header =
      "{'descr': '<f4', 'fortran_order': False, "
      "'shape': (${values.length},), }";
  while ((10 + utf8.encode(header).length + 1) % 16 != 0) {
    header += ' ';
  }
  final headerBytes = utf8.encode('$header\n');
  final bytes = Uint8List(10 + headerBytes.length + values.length * 4);
  bytes.setRange(0, 6, const [0x93, 0x4e, 0x55, 0x4d, 0x50, 0x59]);
  bytes[6] = 1;
  bytes[7] = 0;
  ByteData.sublistView(bytes).setUint16(8, headerBytes.length, Endian.little);
  bytes.setRange(10, 10 + headerBytes.length, headerBytes);
  final data = ByteData.sublistView(bytes);
  for (var index = 0; index < values.length; index++) {
    data.setFloat32(
      10 + headerBytes.length + index * 4,
      values[index],
      Endian.little,
    );
  }
  return bytes;
}
