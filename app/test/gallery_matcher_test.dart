import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/ai/gallery_matcher.dart';
import 'package:visionassist/models/gallery_entry.dart';

void main() {
  final person = GalleryEntry(
    id: 'mom',
    nameEn: 'Mom',
    nameAr: 'أمي',
    kind: GalleryKind.person,
    photos: [
      Uint8List.fromList([1]),
    ],
    createdAt: DateTime.utc(2026),
    consentAt: DateTime.utc(2026),
  );

  test('uses cosine similarity and accepts only above the threshold', () {
    const matcher = GalleryMatcher(personThreshold: 0.8, objectThreshold: 0.9);
    final template = GalleryEmbedding(
      id: 'mom-vector',
      entityId: person.id,
      vector: const [0.8, 0.6],
      modelId: 'mobile-embedder-v1',
      createdAt: DateTime.utc(2026),
    );

    final accepted = matcher.match(
      query: const [1, 0],
      modelId: 'mobile-embedder-v1',
      entities: [person],
      embeddings: [template],
    );
    final rejected = matcher.match(
      query: const [0, 1],
      modelId: 'mobile-embedder-v1',
      entities: [person],
      embeddings: [template],
    );

    expect(accepted.accepted, isTrue);
    expect(accepted.entity?.nameEn, 'Mom');
    expect(rejected.accepted, isFalse);
    expect(rejected.entity, isNull);
  });

  test('refuses vectors from a different embedder or dimension', () {
    const matcher = GalleryMatcher(personThreshold: 0.5, objectThreshold: 0.5);
    final template = GalleryEmbedding(
      id: 'mom-vector',
      entityId: person.id,
      vector: const [1, 0],
      modelId: 'old-model',
      createdAt: DateTime.utc(2026),
    );

    expect(
      matcher
          .match(
            query: const [1, 0],
            modelId: 'new-model',
            entities: [person],
            embeddings: [template],
          )
          .accepted,
      isFalse,
    );
    expect(
      () => matcher.match(
        query: const [1, 0, 0],
        modelId: 'old-model',
        entities: [person],
        embeddings: [template],
      ),
      throwsFormatException,
    );
  });
}
