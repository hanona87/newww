import 'dart:typed_data';
import 'dart:math' as math;

import '../models/gallery_entry.dart';

abstract interface class Embedder {
  bool get isAvailable;
  String get modelId;
  Future<Float32List> embed(Uint8List imageBytes);
}

class EmbedderUnavailable implements Embedder {
  const EmbedderUnavailable();

  @override
  bool get isAvailable => false;

  @override
  String get modelId =>
      throw StateError('No verified embedding model is installed.');

  @override
  Future<Float32List> embed(Uint8List imageBytes) =>
      Future.error(StateError('No verified embedding model is installed.'));
}

class GalleryMatch {
  const GalleryMatch({
    required this.accepted,
    required this.similarity,
    this.entity,
  });

  final bool accepted;
  final double similarity;
  final GalleryEntry? entity;
}

class GalleryMatcher {
  const GalleryMatcher({
    required this.personThreshold,
    required this.objectThreshold,
  });

  final double personThreshold;
  final double objectThreshold;

  GalleryMatch match({
    required List<double> query,
    required String modelId,
    required List<GalleryEntry> entities,
    required List<GalleryEmbedding> embeddings,
    GalleryKind? kind,
  }) {
    final normalizedQuery = _normalize(query);
    final byId = {
      for (final entity in entities)
        if (kind == null || entity.kind == kind) entity.id: entity,
    };
    GalleryEntry? bestEntity;
    var bestScore = -1.0;
    for (final template in embeddings) {
      if (template.modelId != modelId) {
        continue;
      }
      final entity = byId[template.entityId];
      if (entity == null) continue;
      if (template.vector.length != normalizedQuery.length) {
        throw const FormatException(
          'Gallery vector dimension does not match the query embedder.',
        );
      }
      final score = _cosine(normalizedQuery, _normalize(template.vector));
      if (score > bestScore) {
        bestScore = score;
        bestEntity = entity;
      }
    }
    if (bestEntity == null) {
      return const GalleryMatch(accepted: false, similarity: 0);
    }
    final threshold = bestEntity.kind == GalleryKind.person
        ? personThreshold
        : objectThreshold;
    if (threshold < -1 || threshold > 1) {
      throw ArgumentError(
        'Cosine similarity threshold must be between -1 and 1.',
      );
    }
    return GalleryMatch(
      accepted: bestScore >= threshold,
      similarity: bestScore,
      entity: bestScore >= threshold ? bestEntity : null,
    );
  }

  static List<double> _normalize(List<double> values) {
    if (values.isEmpty || values.any((value) => !value.isFinite)) {
      throw const FormatException('Embedding must contain finite values.');
    }
    final norm = values.fold<double>(0, (sum, value) => sum + value * value);
    if (norm <= 0) {
      throw const FormatException('Embedding cannot be a zero vector.');
    }
    final magnitude = math.sqrt(norm);
    return [for (final value in values) value / magnitude];
  }

  static double _cosine(List<double> left, List<double> right) {
    if (left.length != right.length) {
      throw const FormatException('Embedding dimensions do not match.');
    }
    return List.generate(
      left.length,
      (index) => left[index] * right[index],
    ).fold<double>(0, (sum, value) => sum + value).clamp(-1, 1).toDouble();
  }
}
