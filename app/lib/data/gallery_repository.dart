import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import '../models/app_settings.dart';
import '../models/gallery_entry.dart';

abstract interface class GalleryRepository {
  Future<List<GalleryEntry>> listEntries({
    String query = '',
    GalleryKind? kind,
  });
  Future<void> saveEntry(GalleryEntry entry);
  Future<void> saveEntryWithEmbeddings(
    GalleryEntry entry,
    List<GalleryEmbedding> embeddings,
  );
  Future<void> updateEntry(GalleryEntry entry);
  Future<void> deleteEntry(String id);
  Future<void> saveEmbedding(GalleryEmbedding embedding);
  Future<List<GalleryEmbedding>> listEmbeddings({String? entityId});
  Future<void> recordEvent(EventLogRecord event);
  Future<List<EventLogRecord>> listEvents({String? eventType});
  Future<void> saveTestRun(TestRunRecord testRun);
  Future<List<TestRunRecord>> listTestRuns();
  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
  Future<void> saveArtifact(InstalledArtifact artifact);
  Future<InstalledArtifact?> loadArtifact();
  Future<void> clearGallery();
  Future<void> clearLogs();
  Future<void> close();
}

class SqliteGalleryRepository implements GalleryRepository {
  SqliteGalleryRepository._(this._database);

  final Database _database;

  static Future<SqliteGalleryRepository> open() async {
    if (kIsWeb) databaseFactory = databaseFactoryFfiWeb;
    final databasePath = path.join(await getDatabasesPath(), 'visionassist.db');
    final database = await openDatabase(
      databasePath,
      version: 3,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await _createSchema(db, version);
        if (version >= 3) await _migrateV2ToV3(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _migrateV1ToV2(db);
        if (oldVersion < 3) await _migrateV2ToV3(db);
      },
    );
    return SqliteGalleryRepository._(database);
  }

  static Future<void> _createSchema(DatabaseExecutor db, int version) async {
    await db.execute('''
      CREATE TABLE enrolled_entities (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL CHECK (type IN ('person', 'object')),
        name_en TEXT NOT NULL,
        name_ar TEXT NOT NULL,
        created_at TEXT NOT NULL,
        consent_at TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE enrollment_images (
        id TEXT PRIMARY KEY,
        entity_id TEXT NOT NULL REFERENCES enrolled_entities(id) ON DELETE CASCADE,
        image_bytes BLOB NOT NULL,
        created_at TEXT NOT NULL,
        session_id TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE gallery_embeddings (
        id TEXT PRIMARY KEY,
        entity_id TEXT NOT NULL REFERENCES enrolled_entities(id) ON DELETE CASCADE,
        vector BLOB NOT NULL,
        dimension INTEGER NOT NULL,
        model_id TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE settings_kv (
        key TEXT PRIMARY KEY,
        value_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE event_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ts_ms INTEGER NOT NULL,
        event_type TEXT NOT NULL,
        label TEXT,
        score REAL,
        source TEXT NOT NULL,
        detail_json TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE test_runs (
        id TEXT PRIMARY KEY,
        started_at TEXT NOT NULL,
        completed_at TEXT NOT NULL,
        total INTEGER NOT NULL,
        correct INTEGER NOT NULL,
        model_version TEXT,
        report_json TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE ai_artifacts (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        model_bytes BLOB NOT NULL,
        manifest_json TEXT NOT NULL,
        imported_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _migrateV1ToV2(DatabaseExecutor db) async {
    await _createSchema(db, 2);
    await db.execute('''
      INSERT INTO enrolled_entities
        (id, type, name_en, name_ar, created_at, consent_at)
      SELECT id, kind, name, name, created_at, consent_at FROM gallery_entries
    ''');
    await db.execute('''
      INSERT INTO enrollment_images (id, entity_id, image_bytes, created_at)
      SELECT id || ':photo', id, photo, created_at FROM gallery_entries
    ''');
    await db.execute('''
      INSERT INTO event_logs (ts_ms, event_type, source)
      SELECT CAST(strftime('%s', occurred_at) AS INTEGER) * 1000,
             event, 'legacy'
      FROM events
    ''');
    await db.execute('DROP TABLE gallery_entries');
    await db.execute('DROP TABLE events');
    await db.execute('DROP TABLE sessions');
  }

  /// Adds the structured activity columns introduced in schema v3 so the
  /// eight [EventCategory] types can carry an obstacle distance and a status
  /// string (for disconnect / unavailable / error rows).
  static Future<void> _migrateV2ToV3(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE event_logs ADD COLUMN distance_cm REAL');
    await db.execute('ALTER TABLE event_logs ADD COLUMN status TEXT');
  }

  @override
  Future<List<GalleryEntry>> listEntries({
    String query = '',
    GalleryKind? kind,
  }) async {
    final rows = await _database.query(
      'enrolled_entities',
      orderBy: 'created_at DESC',
    );
    final normalizedQuery = query.trim().toLowerCase();
    final entries = <GalleryEntry>[];
    for (final row in rows) {
      final entryKind = GalleryKind.parse(row['type']! as String);
      final nameEn = row['name_en']! as String;
      final nameAr = row['name_ar']! as String;
      if (kind != null && kind != entryKind) continue;
      if (normalizedQuery.isNotEmpty &&
          !nameEn.toLowerCase().contains(normalizedQuery) &&
          !nameAr.toLowerCase().contains(normalizedQuery)) {
        continue;
      }
      final imageRows = await _database.query(
        'enrollment_images',
        columns: ['image_bytes'],
        where: 'entity_id = ?',
        whereArgs: [row['id']],
        orderBy: 'created_at',
      );
      entries.add(
        GalleryEntry(
          id: row['id']! as String,
          nameEn: nameEn,
          nameAr: nameAr,
          kind: entryKind,
          photos: [
            for (final image in imageRows)
              Uint8List.fromList(image['image_bytes']! as List<int>),
          ],
          createdAt: DateTime.parse(row['created_at']! as String),
          consentAt: row['consent_at'] == null
              ? null
              : DateTime.parse(row['consent_at']! as String),
        ),
      );
    }
    return entries;
  }

  @override
  Future<void> saveEntry(GalleryEntry entry) async {
    await saveEntryWithEmbeddings(entry, const []);
  }

  @override
  Future<void> saveEntryWithEmbeddings(
    GalleryEntry entry,
    List<GalleryEmbedding> embeddings,
  ) async {
    _validateEntry(entry, allowNoPhotos: embeddings.isNotEmpty);
    if (embeddings.any((embedding) => embedding.entityId != entry.id)) {
      throw ArgumentError('Every embedding must belong to the imported entity.');
    }
    await _database.transaction((txn) async {
      await txn.insert('enrolled_entities', _entityRow(entry));
      await _insertPhotos(txn, entry);
      for (final embedding in embeddings) {
        await _insertEmbedding(txn, embedding);
      }
    });
  }

  @override
  Future<void> updateEntry(GalleryEntry entry) async {
    _validateEntry(entry, allowNoPhotos: true);
    await _database.transaction((txn) async {
      final count = await txn.update(
        'enrolled_entities',
        _entityRow(entry)..remove('created_at'),
        where: 'id = ?',
        whereArgs: [entry.id],
      );
      if (count == 0) throw StateError('Gallery entry not found: ${entry.id}');
      await txn.delete(
        'enrollment_images',
        where: 'entity_id = ?',
        whereArgs: [entry.id],
      );
      await txn.delete(
        'gallery_embeddings',
        where: 'entity_id = ?',
        whereArgs: [entry.id],
      );
      await _insertPhotos(txn, entry);
    });
  }

  @override
  Future<void> deleteEntry(String id) async {
    final deleted = await _database.delete(
      'enrolled_entities',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (deleted == 0) throw StateError('Gallery entry not found: $id');
  }

  @override
  Future<void> saveEmbedding(GalleryEmbedding embedding) async {
    _validateEmbedding(embedding);
    await _database.insert('gallery_embeddings', {
      ..._embeddingRow(embedding),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<GalleryEmbedding>> listEmbeddings({String? entityId}) async {
    final rows = await _database.query(
      'gallery_embeddings',
      where: entityId == null ? null : 'entity_id = ?',
      whereArgs: entityId == null ? null : [entityId],
    );
    return rows
        .map((row) {
          final bytes = row['vector']! as List<int>;
          final dimension = row['dimension']! as int;
          if (bytes.length != dimension * 4) {
            throw const FormatException(
              'Stored embedding dimension is inconsistent.',
            );
          }
          final data = ByteData.sublistView(Uint8List.fromList(bytes));
          return GalleryEmbedding(
            id: row['id']! as String,
            entityId: row['entity_id']! as String,
            vector: [
              for (var index = 0; index < dimension; index++)
                data.getFloat32(index * 4, Endian.little),
            ],
            modelId: row['model_id']! as String,
            createdAt: DateTime.parse(row['created_at']! as String),
          );
        })
        .toList(growable: false);
  }

  @override
  Future<void> recordEvent(EventLogRecord event) async {
    await _database.insert('event_logs', {
      'ts_ms': event.timestamp.toUtc().millisecondsSinceEpoch,
      'event_type': event.eventType,
      'label': event.label,
      'score': event.score,
      'distance_cm': event.distanceCm,
      'status': event.status,
      'source': event.source,
      'detail_json': event.detail,
    });
  }

  @override
  Future<List<EventLogRecord>> listEvents({String? eventType}) async {
    final rows = await _database.query(
      'event_logs',
      where: eventType == null ? null : 'event_type = ?',
      whereArgs: eventType == null ? null : [eventType],
      orderBy: 'ts_ms DESC',
    );
    return rows
        .map(
          (row) => EventLogRecord(
            id: row['id']! as int,
            timestamp: DateTime.fromMillisecondsSinceEpoch(
              row['ts_ms']! as int,
              isUtc: true,
            ),
            eventType: row['event_type']! as String,
            source: row['source']! as String,
            label: row['label'] as String?,
            score: (row['score'] as num?)?.toDouble(),
            distanceCm: (row['distance_cm'] as num?)?.toDouble(),
            status: row['status'] as String?,
            detail: row['detail_json'] as String?,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> saveTestRun(TestRunRecord testRun) async {
    if (testRun.total < 0 ||
        testRun.correct < 0 ||
        testRun.correct > testRun.total) {
      throw ArgumentError('Test run counts are inconsistent.');
    }
    await _database.insert('test_runs', {
      'id': testRun.id,
      'started_at': testRun.startedAt.toUtc().toIso8601String(),
      'completed_at': testRun.completedAt.toUtc().toIso8601String(),
      'total': testRun.total,
      'correct': testRun.correct,
      'model_version': testRun.modelVersion,
      'report_json': testRun.reportJson,
    });
  }

  @override
  Future<List<TestRunRecord>> listTestRuns() async {
    final rows = await _database.query(
      'test_runs',
      orderBy: 'completed_at DESC',
    );
    return rows
        .map(
          (row) => TestRunRecord(
            id: row['id']! as String,
            startedAt: DateTime.parse(row['started_at']! as String),
            completedAt: DateTime.parse(row['completed_at']! as String),
            total: row['total']! as int,
            correct: row['correct']! as int,
            modelVersion: row['model_version'] as String?,
            reportJson: row['report_json']! as String,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<AppSettings> loadSettings() async {
    final rows = await _database.query(
      'settings_kv',
      columns: ['value_json'],
      where: 'key = ?',
      whereArgs: ['app_settings'],
      limit: 1,
    );
    return rows.isEmpty
        ? const AppSettings()
        : AppSettings.decode(rows.single['value_json']! as String);
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _validateSettings(settings);
    await _database.insert('settings_kv', {
      'key': 'app_settings',
      'value_json': settings.encode(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> saveArtifact(InstalledArtifact artifact) async {
    if (artifact.modelBytes.isEmpty) {
      throw ArgumentError.value(artifact.modelBytes, 'modelBytes');
    }
    await _database.insert('ai_artifacts', {
      'id': 1,
      'model_bytes': artifact.modelBytes,
      'manifest_json': artifact.manifestJson,
      'imported_at': artifact.importedAt.toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<InstalledArtifact?> loadArtifact() async {
    final rows = await _database.query(
      'ai_artifacts',
      where: 'id = 1',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return InstalledArtifact(
      modelBytes: Uint8List.fromList(row['model_bytes']! as List<int>),
      manifestJson: row['manifest_json']! as String,
      importedAt: DateTime.parse(row['imported_at']! as String),
    );
  }

  @override
  Future<void> clearGallery() async {
    await _database.delete('enrolled_entities');
  }

  @override
  Future<void> clearLogs() async {
    await _database.delete('event_logs');
    await _database.delete('test_runs');
  }

  @override
  Future<void> close() => _database.close();

  static Map<String, Object?> _entityRow(GalleryEntry entry) => {
    'id': entry.id,
    'type': entry.kind.name,
    'name_en': entry.nameEn.trim(),
    'name_ar': entry.nameAr.trim(),
    'created_at': entry.createdAt.toUtc().toIso8601String(),
    'consent_at': entry.consentAt?.toUtc().toIso8601String(),
  };

  static void _validateEntry(
    GalleryEntry entry, {
    bool allowNoPhotos = false,
  }) {
    if (entry.nameEn.trim().isEmpty || entry.nameAr.trim().isEmpty) {
      throw ArgumentError('Both English and Arabic names are required.');
    }
    if ((!allowNoPhotos && entry.photos.isEmpty) ||
        entry.photos.any((photo) => photo.isEmpty)) {
      throw ArgumentError(
        'At least one non-empty enrollment image is required.',
      );
    }
    if (entry.kind == GalleryKind.person && entry.consentAt == null) {
      throw StateError('Person enrollment requires recorded consent.');
    }
  }

  static void _validateEmbedding(GalleryEmbedding embedding) {
    if (embedding.vector.isEmpty ||
        embedding.vector.any((value) => !value.isFinite) ||
        embedding.modelId.trim().isEmpty) {
      throw ArgumentError('Embedding vector and model id must be valid.');
    }
  }

  static Map<String, Object?> _embeddingRow(GalleryEmbedding embedding) {
    final bytes = Uint8List(embedding.vector.length * 4);
    final data = ByteData.sublistView(bytes);
    for (var index = 0; index < embedding.vector.length; index++) {
      data.setFloat32(index * 4, embedding.vector[index], Endian.little);
    }
    return {
      'id': embedding.id,
      'entity_id': embedding.entityId,
      'vector': bytes,
      'dimension': embedding.vector.length,
      'model_id': embedding.modelId,
      'created_at': embedding.createdAt.toUtc().toIso8601String(),
    };
  }

  static void _validateSettings(AppSettings settings) {
    if (!{'en', 'ar'}.contains(settings.languageCode) ||
        settings.speechRate < 0 ||
        settings.speechRate > 1 ||
        settings.speechPitch < 0.5 ||
        settings.speechPitch > 2 ||
        settings.detectionConfidence < 0 ||
        settings.detectionConfidence > 1 ||
        settings.nmsIou < 0 ||
        settings.nmsIou > 1 ||
        settings.personSimilarity < -1 ||
        settings.personSimilarity > 1 ||
        settings.objectSimilarity < -1 ||
        settings.objectSimilarity > 1 ||
        settings.criticalDistanceCm < 0 ||
        settings.warningDistanceCm < settings.criticalDistanceCm ||
        settings.warningDistanceCm > 300 ||
        settings.vibrationIntensity < 0 ||
        settings.vibrationIntensity > 100 ||
        settings.speechDebounceMs < 0 ||
        settings.processEveryNthFrame < 1) {
      throw ArgumentError(
        'One or more settings are outside their supported range.',
      );
    }
  }

  static Future<void> _insertPhotos(Transaction txn, GalleryEntry entry) async {
    for (var index = 0; index < entry.photos.length; index++) {
      await txn.insert('enrollment_images', {
        'id': '${entry.id}:$index',
        'entity_id': entry.id,
        'image_bytes': entry.photos[index],
        'created_at': entry.createdAt.toUtc().toIso8601String(),
      });
    }
  }

  static Future<void> _insertEmbedding(
    Transaction txn,
    GalleryEmbedding embedding,
  ) async {
    _validateEmbedding(embedding);
    await txn.insert('gallery_embeddings', _embeddingRow(embedding));
  }
}

class InMemoryGalleryRepository implements GalleryRepository {
  final Map<String, GalleryEntry> _entries = {};
  final Map<String, GalleryEmbedding> _embeddings = {};
  final List<EventLogRecord> _events = [];
  final List<TestRunRecord> _testRuns = [];
  AppSettings _settings = const AppSettings();
  InstalledArtifact? _artifact;

  @override
  Future<List<GalleryEntry>> listEntries({
    String query = '',
    GalleryKind? kind,
  }) async {
    final normalizedQuery = query.trim().toLowerCase();
    final entries =
        _entries.values
            .where(
              (entry) =>
                  (kind == null || entry.kind == kind) &&
                  (normalizedQuery.isEmpty ||
                      entry.nameEn.toLowerCase().contains(normalizedQuery) ||
                      entry.nameAr.toLowerCase().contains(normalizedQuery)),
            )
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  @override
  Future<void> saveEntry(GalleryEntry entry) async {
    await saveEntryWithEmbeddings(entry, const []);
  }

  @override
  Future<void> saveEntryWithEmbeddings(
    GalleryEntry entry,
    List<GalleryEmbedding> embeddings,
  ) async {
    SqliteGalleryRepository._validateEntry(
      entry,
      allowNoPhotos: embeddings.isNotEmpty,
    );
    if (_entries.containsKey(entry.id)) {
      throw StateError('Gallery entry already exists: ${entry.id}');
    }
    if (embeddings.any((embedding) => embedding.entityId != entry.id)) {
      throw ArgumentError('Every embedding must belong to the imported entity.');
    }
    for (final embedding in embeddings) {
      SqliteGalleryRepository._validateEmbedding(embedding);
      if (_embeddings.containsKey(embedding.id)) {
        throw StateError('Gallery embedding already exists: ${embedding.id}');
      }
    }
    _entries[entry.id] = entry;
    for (final embedding in embeddings) {
      _embeddings[embedding.id] = embedding;
    }
  }

  @override
  Future<void> updateEntry(GalleryEntry entry) async {
    SqliteGalleryRepository._validateEntry(entry, allowNoPhotos: true);
    if (!_entries.containsKey(entry.id)) {
      throw StateError('Gallery entry not found: ${entry.id}');
    }
    _entries[entry.id] = entry;
  }

  @override
  Future<void> deleteEntry(String id) async {
    if (_entries.remove(id) == null) {
      throw StateError('Gallery entry not found: $id');
    }
    _embeddings.removeWhere((_, embedding) => embedding.entityId == id);
  }

  @override
  Future<void> saveEmbedding(GalleryEmbedding embedding) async {
    if (!_entries.containsKey(embedding.entityId)) {
      throw StateError('Embedding entity is not in the local gallery.');
    }
    if (embedding.vector.isEmpty ||
        embedding.vector.any((value) => !value.isFinite) ||
        embedding.modelId.trim().isEmpty) {
      throw ArgumentError('Embedding vector and model id must be valid.');
    }
    _embeddings[embedding.id] = embedding;
  }

  @override
  Future<List<GalleryEmbedding>> listEmbeddings({String? entityId}) async => [
    for (final embedding in _embeddings.values)
      if (entityId == null || embedding.entityId == entityId) embedding,
  ];

  @override
  Future<void> recordEvent(EventLogRecord event) async {
    _events.add(event);
  }

  @override
  Future<List<EventLogRecord>> listEvents({String? eventType}) async => [
    for (final event in _events.reversed)
      if (eventType == null || event.eventType == eventType) event,
  ];

  @override
  Future<void> saveTestRun(TestRunRecord testRun) async {
    _testRuns.add(testRun);
  }

  @override
  Future<List<TestRunRecord>> listTestRuns() async =>
      List.unmodifiable(_testRuns.reversed);

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    SqliteGalleryRepository._validateSettings(settings);
    _settings = settings;
  }

  @override
  Future<void> saveArtifact(InstalledArtifact artifact) async {
    _artifact = artifact;
  }

  @override
  Future<InstalledArtifact?> loadArtifact() async => _artifact;

  @override
  Future<void> clearGallery() async {
    _entries.clear();
    _embeddings.clear();
  }

  @override
  Future<void> clearLogs() async {
    _events.clear();
    _testRuns.clear();
  }

  @override
  Future<void> close() async {}

  Uint8List? photoFor(String id) {
    final photos = _entries[id]?.photos;
    return photos == null || photos.isEmpty ? null : photos.first;
  }
}
