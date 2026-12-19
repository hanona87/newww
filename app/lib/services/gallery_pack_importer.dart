import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as paths;

import '../data/gallery_repository.dart';
import '../models/gallery_entry.dart';

class ImportedGalleryIdentity {
  const ImportedGalleryIdentity({
    required this.entry,
    required this.embedding,
  });

  final GalleryEntry entry;
  final GalleryEmbedding embedding;
}

class GalleryPackImporter {
  static const maxZipBytes = 128 * 1024 * 1024;
  static const maxExpandedBytes = 512 * 1024 * 1024;
  static const maxThumbnailBytes = 4 * 1024 * 1024;

  static List<ImportedGalleryIdentity> validate(
    Uint8List zipBytes, {
    required bool consentConfirmed,
  }) {
    if (!consentConfirmed) {
      throw StateError(
        'Explicit permission is required before importing a gallery pack.',
      );
    }
    if (zipBytes.isEmpty || zipBytes.length > maxZipBytes) {
      throw const FormatException('Gallery ZIP is empty or exceeds 128 MiB.');
    }
    final archive = ZipDecoder().decodeBytes(
      zipBytes,
      verify: true,
      throwOnError: true,
    );
    if (archive.files.length > 20000 ||
        archive.files.fold<int>(0, (sum, file) => sum + file.size) >
            maxExpandedBytes) {
      throw const FormatException(
        'Gallery pack contains too many or oversized files.',
      );
    }
    final files = <String, ArchiveFile>{};
    for (final file in archive.files.where((file) => file.isFile)) {
      if (files.containsKey(file.name)) {
        throw FormatException('Gallery pack has duplicate path: ${file.name}');
      }
      files[file.name] = file;
    }
    Uint8List read(String name) {
      final file = files[name];
      if (file == null) throw FormatException('Gallery pack is missing $name.');
      return file.content;
    }

    final indexPaths = files.keys
        .where((name) => paths.posix.basename(name) == 'gallery_index.json')
        .toList()
      ..sort();
    final imported = <ImportedGalleryIdentity>[];
    final seenIds = <String>{};
    for (final indexPath in indexPaths) {
      final index = jsonDecode(utf8.decode(read(indexPath)));
      if (index is! Map<String, dynamic> || index['entries'] is! Map) continue;
      final entries = index['entries'] as Map;
      if (entries.isEmpty) continue;
      final modelId = index['embedding_model'];
      final dimension = index['embedding_dimension'];
      final metric = index['metric'];
      if (index['version'] != 2 ||
          modelId is! String ||
          modelId.trim().isEmpty ||
          dimension is! int ||
          dimension <= 0 ||
          metric != 'cosine') {
        throw FormatException('Gallery index metadata is invalid: $indexPath');
      }
      final defaultKind = indexPath.contains('/people/')
          ? GalleryKind.person
          : indexPath.contains('/objects/')
              ? GalleryKind.object
              : null;
      final parent = paths.posix.dirname(indexPath);
      for (final item in entries.entries) {
        if (item.key is! String || item.value is! Map) {
          throw FormatException('Invalid identity record in $indexPath.');
        }
        final identity = item.value as Map;
        final rawId = item.key as String;
        final rawType = identity['type'];
        final kind = rawType is String
            ? GalleryKind.parse(rawType)
            : defaultKind;
        if (kind == null) {
          throw FormatException('Identity $rawId has no person/object type.');
        }
        final nameEn = identity['name_en'];
        final nameAr = identity['name_ar'];
        final embeddingPath = identity['embedding_file'];
        final thumbnailPath = identity['thumbnail'];
        if (rawId.trim().isEmpty ||
            nameEn is! String ||
            nameEn.trim().isEmpty ||
            nameAr is! String ||
            nameAr.trim().isEmpty ||
            embeddingPath is! String ||
            (thumbnailPath != null && thumbnailPath is! String)) {
          throw FormatException(
            'Identity $rawId is missing names or local files.',
          );
        }
        final id = '${kind.name}:$rawId';
        if (!seenIds.add(id)) {
          throw FormatException('Gallery pack has duplicate identity id: $id');
        }
        final vectorPath = _resolveArchivePath(parent, embeddingPath);
        final vector = _readEmbedding(read(vectorPath), dimension);
        final photos = <Uint8List>[];
        if (thumbnailPath is String) {
          final imagePath = _resolveArchivePath(parent, thumbnailPath);
          final thumbnail = read(imagePath);
          if (thumbnail.isEmpty || thumbnail.length > maxThumbnailBytes) {
            throw FormatException(
              'Thumbnail is empty or too large: $imagePath',
            );
          }
          photos.add(thumbnail);
        }
        final now = DateTime.now().toUtc();
        imported.add(
          ImportedGalleryIdentity(
            entry: GalleryEntry(
              id: id,
              nameEn: nameEn,
              nameAr: nameAr,
              kind: kind,
              photos: photos,
              createdAt: now,
              consentAt: kind == GalleryKind.person ? now : null,
            ),
            embedding: GalleryEmbedding(
              id: '$id:gallery-pack',
              entityId: id,
              vector: vector,
              modelId: modelId,
              createdAt: now,
            ),
          ),
        );
      }
    }
    if (imported.isEmpty) {
      throw const FormatException(
        'Gallery pack contains no supported gallery_index.json entries.',
      );
    }
    return imported;
  }

  static Future<int> importInto(
    Uint8List zipBytes,
    GalleryRepository repository, {
    required bool consentConfirmed,
  }) async {
    final identities = validate(
      zipBytes,
      consentConfirmed: consentConfirmed,
    );
    final existing = await repository.listEntries();
    final existingIds = existing.map((entry) => entry.id).toSet();
    final collisions = identities
        .map((identity) => identity.entry.id)
        .where(existingIds.contains)
        .toList();
    if (collisions.isNotEmpty) {
      throw StateError(
        'Gallery import would overwrite existing identities: '
        '${collisions.join(', ')}',
      );
    }
    for (final identity in identities) {
      await repository.saveEntryWithEmbeddings(
        identity.entry,
        [identity.embedding],
      );
    }
    return identities.length;
  }

  static String _resolveArchivePath(String parent, String relative) {
    if (relative.startsWith('/') || relative.contains(r'\')) {
      throw FormatException(
        'Gallery file path must be a safe relative path: $relative',
      );
    }
    final resolved = paths.posix.normalize(paths.posix.join(parent, relative));
    if (resolved == '..' || resolved.startsWith('../')) {
      throw FormatException('Gallery file path escapes the pack: $relative');
    }
    return resolved;
  }

  static List<double> _readEmbedding(Uint8List bytes, int expectedDimension) {
    if (bytes.length > 4 * 1024 * 1024) {
      throw const FormatException('Gallery embedding exceeds the 4 MiB limit.');
    }
    if (bytes.length >= 10 &&
        bytes[0] == 0x93 &&
        ascii.decode(bytes.sublist(1, 6), allowInvalid: true) == 'NUMPY') {
      return _readNpy(bytes, expectedDimension);
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! List || decoded.length != expectedDimension) {
      throw const FormatException(
        'Gallery JSON embedding dimension is invalid.',
      );
    }
    final vector = decoded.map<double>((value) {
      if (value is! num || !value.isFinite) {
        throw const FormatException(
          'Gallery embedding contains a non-finite value.',
        );
      }
      return value.toDouble();
    }).toList(growable: false);
    _validateNorm(vector);
    return vector;
  }

  static List<double> _readNpy(Uint8List bytes, int expectedDimension) {
    final major = bytes[6];
    if (major < 1 || major > 3) {
      throw const FormatException('Unsupported NumPy embedding version.');
    }
    final prefixLength = major == 1 ? 10 : 12;
    if (bytes.length < prefixLength) {
      throw const FormatException('NumPy embedding header is truncated.');
    }
    final view = ByteData.sublistView(bytes);
    final headerLength = switch (major) {
      1 => view.getUint16(8, Endian.little),
      2 || 3 => view.getUint32(8, Endian.little),
      _ => throw const FormatException('Unsupported NumPy embedding version.'),
    };
    final payloadOffset = prefixLength + headerLength;
    if (payloadOffset > bytes.length) {
      throw const FormatException('NumPy embedding header is truncated.');
    }
    final header = utf8.decode(bytes.sublist(prefixLength, payloadOffset));
    final dtype = RegExp(r'''['"]descr['"]\s*:\s*['"]([^'"]+)['"]''')
        .firstMatch(header)
        ?.group(1);
    final shape = RegExp(r'''['"]shape['"]\s*:\s*\(\s*(\d+)\s*,?\s*\)''')
        .firstMatch(header)
        ?.group(1);
    final fortranOrder = RegExp(r'''['"]fortran_order['"]\s*:\s*False''')
        .hasMatch(header);
    if ((dtype != '<f4' && dtype != '=f4') ||
        shape == null ||
        int.tryParse(shape) != expectedDimension ||
        !fortranOrder ||
        bytes.length - payloadOffset != expectedDimension * 4) {
      throw const FormatException(
        'NumPy embedding must be a little-endian, one-dimensional float32 '
        'vector of the declared size.',
      );
    }
    final data = ByteData.sublistView(bytes, payloadOffset);
    final vector = [
      for (var index = 0; index < expectedDimension; index++)
        data.getFloat32(index * 4, Endian.little),
    ];
    _validateNorm(vector);
    return vector;
  }

  static void _validateNorm(List<double> vector) {
    final normSquared =
        vector.fold<double>(0, (sum, value) => sum + value * value);
    if (!normSquared.isFinite || normSquared <= 0) {
      throw const FormatException(
        'Gallery embedding must be a non-zero finite vector.',
      );
    }
  }
}
