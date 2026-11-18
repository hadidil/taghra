import 'dart:convert';

import '../domain/essential.dart';
import '../domain/essential_review.dart';
import 'local_store.dart';

const essentialReviewKey = 'taghra.essentialReview.v1';

Map<String, EssentialReview> loadEssentialReviews(LocalStore store) {
  final raw = store.read(essentialReviewKey);
  if (raw == null) return {};
  try {
    final decoded = jsonDecode(raw) as Map;
    final reviews = <String, EssentialReview>{};
    for (final entry in decoded.entries) {
      try {
        final value = entry.value as Map;
        final answeredAt = DateTime.parse(value['answeredAt'] as String);
        final expiresAt = DateTime.parse(value['expiresAt'] as String);
        if (!expiresAt.isAfter(answeredAt)) {
          throw const FormatException('Invalid review deadline');
        }
        reviews[entry.key as String] = EssentialReview(
          decision: EssentialDecision.values.byName(
            value['decision'] as String,
          ),
          answeredAt: answeredAt,
          expiresAt: expiresAt,
          contextKey: value['contextKey'] as String,
        );
      } catch (_) {
        store.reportCorruption(essentialReviewKey);
      }
    }
    return reviews;
  } catch (_) {
    store.reportCorruption(essentialReviewKey);
    return {};
  }
}

Future<void> saveEssentialReviews(
  LocalStore store,
  Map<String, EssentialReview> reviews,
) {
  store.ensureWritable([essentialReviewKey]);
  return store.write(
    essentialReviewKey,
    jsonEncode({
      for (final entry in reviews.entries)
        entry.key: {
          'decision': entry.value.decision.name,
          'answeredAt': entry.value.answeredAt.toUtc().toIso8601String(),
          'expiresAt': entry.value.expiresAt.toUtc().toIso8601String(),
          'contextKey': entry.value.contextKey,
        },
    }),
  );
}
