import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:string_similarity/string_similarity.dart';

import '../parser/voice_amount.dart';

/// Persists user-taught voice phrase → category mappings so the app can
/// recognize them on future voice inputs.
///
/// Storage: a single SharedPreferences key holding a JSON map of
/// `{ "phrase": "categoryId", ... }`. Phrases are the residual description
/// (amount, currency, and action words already stripped).
class VoiceLearningService {
  static const _prefsKey = 'voice_learning_phrases';

  static final VoiceLearningService _instance =
      VoiceLearningService._internal();
  factory VoiceLearningService() => _instance;
  VoiceLearningService._internal();

  SharedPreferences? _prefs;
  final Map<String, String> _learned = {}; // normalized phrase -> categoryId
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_prefsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<dynamic, dynamic>;
        _learned.addAll(
          decoded.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ),
        );
      } catch (_) {
        // Corrupt cache — start fresh.
        _learned.clear();
      }
    }
    _initialized = true;
  }

  /// Returns the learned categoryId for an exact normalized phrase match, or null.
  String? recall(String phrase) {
    final normalized = normalizeVoiceText(phrase);
    return normalized.isNotEmpty ? _learned[normalized] : null;
  }

  /// Learns a phrase → categoryId mapping and persists it.
  Future<void> learn(String phrase, String categoryId) async {
    final normalized = normalizeVoiceText(phrase);
    if (normalized.isEmpty || categoryId.isEmpty) return;
    _learned[normalized] = categoryId;
    await _prefs?.setString(_prefsKey, jsonEncode(_learned));
  }

  /// Fuzzy-matches [text] against learned phrases. Returns the best match
  /// above [threshold] if it beats the runner-up by [margin], otherwise null.
  ({String? categoryId, String matchedPhrase, double score})? fuzzyRecall(
    String text, {
    double threshold = 0.86,
    double margin = 0.08,
  }) {
    final normalized = normalizeVoiceText(text);
    if (normalized.isEmpty || _learned.isEmpty) return null;

    final scored = <(String phrase, String categoryId, double score)>[];
    for (final entry in _learned.entries) {
      final phrase = entry.key;
      if (phrase.isEmpty) continue;

      var score = normalized.similarityTo(phrase);
      // Also check token-level similarity for multi-word learned phrases.
      for (final token in normalized.split(' ')) {
        if (token.isNotEmpty) {
          final tokenScore = token.similarityTo(phrase);
          if (tokenScore > score) score = tokenScore;
        }
      }
      if (score >= threshold) {
        scored.add((phrase, entry.value, score));
      }
    }

    if (scored.isEmpty) return null;
    scored.sort((a, b) => b.$3.compareTo(a.$3));
    final best = scored.first;
    final close = scored
        .where((e) => best.$3 - e.$3 < margin)
        .toList(growable: false);
    if (close.length != 1) return null;

    return (categoryId: best.$2, matchedPhrase: best.$1, score: best.$3);
  }

  /// All learned mappings (for diagnostics / debugging).
  Map<String, String> get allLearned => Map.unmodifiable(_learned);

  /// Learned phrases available for synchronous lookup (may be empty until
  /// [init] completes).
  Map<String, String> get learned => Map.unmodifiable(_learned);
}
