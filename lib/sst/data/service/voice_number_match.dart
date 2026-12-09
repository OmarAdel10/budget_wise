import 'package:string_similarity/string_similarity.dart';

import '../parser/voice_amount.dart';

const _fuzzyThreshold = 0.86;
const _fuzzyMargin = 0.08;

/// Fuzzy-match a word against known voice number words.
///
/// Returns the matched key from [voiceNumberWords] when a single confident
/// match exists above [_fuzzyThreshold] with a [_fuzzyMargin] gap to the
/// runner-up. Returns null when no match or an ambiguous match exists.
///
/// Exact match is tried first so correct spellings never degrade.
String? fuzzyVoiceNumber(String word) {
  final normalized = normalizeVoiceText(word);
  if (normalized.isEmpty) return null;

  // Exact match first — correct spellings are never fuzzy-matched.
  if (voiceNumberWords.containsKey(normalized)) return normalized;

  final scored = <(String word, double score)>{};
  for (final candidate in voiceNumberWords.keys) {
    final score = normalized.similarityTo(candidate);
    if (score >= _fuzzyThreshold) {
      scored.add((candidate, score));
    }
  }

  if (scored.isEmpty) return null;

  final sorted = scored.toList()..sort((a, b) => b.$2.compareTo(a.$2));
  final best = sorted.first;
  final close = sorted
      .where((entry) => best.$2 - entry.$2 < _fuzzyMargin)
      .toList(growable: false);

  return close.length == 1 ? best.$1 : null;
}
