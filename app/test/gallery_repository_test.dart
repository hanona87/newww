import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:visionassist/data/gallery_repository.dart';
import 'package:visionassist/models/app_settings.dart';
import 'package:visionassist/models/gallery_entry.dart';

void main() {
  test(
    'person enrollment requires consent and stores multiple local images',
    () async {
      final repository = InMemoryGalleryRepository();
      final entry = GalleryEntry(
        id: 'person-1',
        nameEn: 'Test Person',
        nameAr: 'شخص تجريبي',
        kind: GalleryKind.person,
        photos: [
          Uint8List.fromList([1, 2, 3]),
          Uint8List.fromList([4, 5, 6]),
          Uint8List.fromList([7, 8, 9]),
        ],
        createdAt: DateTime.utc(2026),
        consentAt: null,
      );

      await expectLater(repository.saveEntry(entry), throwsStateError);
      final saved = GalleryEntry(
        id: entry.id,
        nameEn: entry.nameEn,
        nameAr: entry.nameAr,
        kind: entry.kind,
        photos: entry.photos,
        createdAt: entry.createdAt,
        consentAt: DateTime.utc(2026),
      );
      await repository.saveEntry(saved);

      expect(
        (await repository.listEntries(query: 'شخص')).single.photos,
        hasLength(3),
      );
      await repository.saveEmbedding(
        GalleryEmbedding(
          id: 'e1',
          entityId: entry.id,
          vector: const [1, 0],
          modelId: 'embedder-v1',
          createdAt: DateTime.utc(2026),
        ),
      );
      expect(await repository.listEmbeddings(entityId: entry.id), hasLength(1));

      await repository.deleteEntry(entry.id);
      expect(await repository.listEntries(), isEmpty);
      expect(await repository.listEmbeddings(), isEmpty);
    },
  );

  test('settings and privacy log clearing are persisted by the repository boundary', () async {
    final repository = InMemoryGalleryRepository();
    final settings = const AppSettings().copyWith(
      languageCode: 'ar',
      highContrast: true,
    );
    await repository.saveSettings(settings);
    expect((await repository.loadSettings()).languageCode, 'ar');
    expect((await repository.loadSettings()).highContrast, isTrue);

    await repository.recordEvent(
      EventLogRecord(
        id: null,
        timestamp: DateTime.utc(2026),
        eventType: 'obstacle',
        source: 'mock',
      ),
    );
    expect(await repository.listEvents(), hasLength(1));
    await repository.clearLogs();
    expect(await repository.listEvents(), isEmpty);
  });
}
