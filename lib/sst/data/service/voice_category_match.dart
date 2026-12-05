import 'package:string_similarity/string_similarity.dart';

import '../parser/voice_amount.dart';

typedef VoiceCategoryCandidate<T> = ({T category, String title});

/// Conservative category aliases. Each label set maps a category identity to
/// phrases that are strong evidence for that identity in Egyptian Arabic.
///
/// Keep these narrow: a hint must not be plausible evidence for another
/// category group, otherwise the resolver would return an ambiguous match.
const _aliases = <List<String>, List<String>>{
  ['food', 'food & dining', 'أكل', 'الأكل', 'طعام', 'مطاعم']: [
    'أكل',
    'الأكل',
    'للأكل',
    'بيتزا',
    'مطعم',
    'ساندوتش',
    'فول',
    'طعمية',
    'فول وطعمية',
    'فول مدمس',
    'فول',
    'كشري',
    'مكرونة',
    'أرز',
    'دجاج',
    'لحمة',
    'سمك',
    'فطيرة',
    'حلويات',
    'شوكولاتة',
    'آيس كريم',
    'عصير',
    'قهوة',
    'شاي',
  ],
  ['fuel', 'petrol', 'car fuel', 'وقود', 'الوقود', 'بنزين', 'البنزين']: [
    'بنزين',
    'البنزين',
    'وقود',
    'الوقود',
    'سولار',
    'جاز',
    'أوكتين',
  ],
  ['transportation', 'transport', 'مواصلات', 'المواصلات', 'النقل']: [
    'مواصلات',
    'موصلات',
    'المواصلات',
    'مواصله',
    'أوبر',
    'تاكسي',
    'مترو',
    'أتوبيس',
    'ميكروباص',
    'سرفيس',
    'توك توك',
    'موقف',
    'أجرة',
  ],
  ['salary', 'مرتب', 'المرتب', 'راتب', 'الراتب', 'راتبي']: [
    'مرتب',
    'المرتب',
    'راتب',
    'الراتب',
    'راتبي',
    // Receipt + salary noun compounds. The noun hints above already cover the
    // common forms; these make the intended phrase explicit and keep the
    // alias table readable for ASR variants.
    'اخدت مرتب',
    'اخدت المرتب',
    'اخذت مرتب',
    'اخذت المرتب',
    'اخت مرتب',
    'اخت المرتب',
    // Observed salary-receipt cues. Bare "ابط" is handled separately as a
    // weak cue so unrelated speech such as "ابط الكورة" stays unmatched.
    'ابطت',
    'قبضت',
    'قبضنا',
  ],
  ['utilities', 'bills', 'فواتير']: [
    'الكهربا',
    'الكهرباء',
    'الغاز',
    'فاتورة',
    'فواتير',
    'ماء',
    'المايه',
    'الإنترنت',
    'النت',
    'الباقه',
    'الارضي',
    'تليفون',
    'خط',
  ],
  ['rent', 'إيجار']: ['الإيجار', 'إيجار', 'شقة', 'سكن'],
};

/// Words that describe the transaction rather than its category. Fuzzy
/// matching must not treat these as category evidence.
const _fuzzyIgnored = <String>{
  // Transaction actions and income cues.
  'صرفت',
  'دفعت',
  'اشتريت',
  'جبت',
  'طلبت',
  'سددت',
  'كلفني',
  'كلفتني',
  'قبضت',
  'استلمت',
  'كسبت',
  'جالي',
  'جاليلي',
  'وصلني',
  'استلمنا',
  'قبضنا',
  'اخذت',
  'اخدت',
  'ابط',
  'ابطت',
  'نزل',
  'حولت',
  'سحبت',
  'اودعت',
  'شحنت',
  'حطيت',
  'نقلت',
  'سلفت',
  'استلفت',
  'اقترضت',
  // Relative dates.
  'النهارده',
  'نهارده',
  'اليوم',
  'امبارح',
  'مبارح',
  'امس',
  'بكره',
  'بكرة',
  'السبت',
  'الاحد',
  'الاتنين',
  'الثلاثاء',
  'التلات',
  'الاربعاء',
  'الاربع',
  'الخميس',
  'الجمعه',
  // Generic transaction, account, and connector words.
  'من',
  'علي',
  'في',
  'مع',
  'عشان',
  'مقابل',
  'كاش',
  'نقدي',
  'نقدا',
  'حساب',
  'الحساب',
  'حسابي',
  'بطاقه',
  'البطاقه',
  'بنك',
  'البنك',
  'محفظه',
  'المحفظه',
  'محفظتي',
  'فيزا',
  'الفيزا',
  'كارت',
  'الكارت',
  'و',
  'او',
  'بس',
  'لكن',
  'لا',
  'قصدي',
  'ده',
  'دي',
  'دا',
};

const _fuzzyThreshold = 0.80;
const _fuzzyMargin = 0.08;

bool _containsPhrase(String text, String phrase) {
  final normalized = normalizeVoiceText(phrase);
  return normalized.isNotEmpty && ' $text '.contains(' $normalized ');
}

List<String> _meaningfulTokens(String text) {
  return text
      .split(' ')
      .where((word) => word.length >= 3)
      .where((word) => !_fuzzyIgnored.contains(word))
      .where((word) => !isVoiceNumber(word))
      .where((word) => !isVoiceCurrency(word))
      .toList(growable: false);
}

({int matches, T? category, String? matchedPhrase}) _fuzzyMatch<T>(
  String text,
  List<VoiceCategoryCandidate<T>> candidates,
) {
  final tokens = _meaningfulTokens(text);
  if (tokens.isEmpty) return (matches: 0, category: null, matchedPhrase: null);
  final phrase = tokens.join(' ');

  final scored = <({VoiceCategoryCandidate<T> item, double score})>[];
  for (final item in candidates) {
    final title = normalizeVoiceText(item.title);
    if (title.isEmpty || _fuzzyIgnored.contains(title)) continue;

    var score = phrase.similarityTo(title);
    for (final token in tokens) {
      final tokenScore = token.similarityTo(title);
      if (tokenScore > score) score = tokenScore;
    }
    if (score >= _fuzzyThreshold) {
      scored.add((item: item, score: score));
    }
  }

  if (scored.isEmpty) return (matches: 0, category: null, matchedPhrase: null);
  scored.sort((a, b) => b.score.compareTo(a.score));
  final best = scored.first;
  final close = scored
      .where((entry) => best.score - entry.score < _fuzzyMargin)
      .toList(growable: false);
  if (close.length != 1) {
    return (matches: close.length, category: null, matchedPhrase: null);
  }
  return (
    matches: 1,
    category: best.item.category,
    matchedPhrase: best.item.title,
  );
}

bool _isSalaryTitle(String title) {
  final normalized = normalizeVoiceText(title);
  for (final entry in _aliases.entries) {
    if (!entry.key.contains('salary')) continue;
    if (entry.key.any((label) => normalizeVoiceText(label) == normalized)) {
      return true;
    }
  }
  return false;
}

({String strategy, int matches, T? category, String? matchedPhrase})
matchVoiceCategory<T>({
  required String description,
  String? source,
  required List<VoiceCategoryCandidate<T>> candidates,
  Map<String, String>? learnedPhrases,
  T? Function(String id)? categoryById,
}) {
  final text = normalizeVoiceText(description);
  // The parser removes a leading income cue from the description, so a clause
  // such as "أبطت خمس تلاف جنيه" can arrive with an empty description. Use the
  // full source only for alias evidence in that case; exact and fuzzy matching
  // stay description-only to avoid treating account words as categories.
  final aliasText = text.isEmpty && source != null
      ? normalizeVoiceText(source)
      : text;

  // 1. Exact user-defined category name. This is always stronger than any
  // alias or fuzzy result. Match bidirectionally so "مواصلات" matches
  // "مواصلات عامة" and vice versa; prefer exact equality when multiple
  // candidates match.
  final named = <VoiceCategoryCandidate<T>>[];
  for (final item in candidates) {
    final t = normalizeVoiceText(item.title);
    if (_containsPhrase(text, t) || _containsPhrase(t, text)) {
      named.add(item);
    }
  }
  if (named.isNotEmpty) {
    // Prefer exact equality over substring containment.
    final exact = named
        .where((i) => normalizeVoiceText(i.title) == text)
        .toList(growable: false);
    final best = exact.isNotEmpty ? exact : named;
    String? matchedPhraseVal;
    if (best.length == 1) {
      final bestText = normalizeVoiceText(text);
      final bestTitle = normalizeVoiceText(best.single.title);
      matchedPhraseVal = bestText.contains(bestTitle) ? bestTitle : bestText;
    }
    return (
      strategy: 'exact_category_phrase',
      matches: best.length,
      category: best.length == 1 ? best.single.category : null,
      matchedPhrase: matchedPhraseVal,
    );
  }

  // 2. Explicit domain aliases. Track the hint that matched so the caller can
  // remove the category evidence from the user-facing description.
  final aliases = <({VoiceCategoryCandidate<T> item, String hint})>[];
  for (final item in candidates) {
    final title = normalizeVoiceText(item.title);
    for (final entry in _aliases.entries) {
      if (!entry.key.any((label) => normalizeVoiceText(label) == title)) {
        continue;
      }
      String? hint;
      // Prefer the longest (most specific) hint so "فول وطعمية" wins over
      // "فول" or "طعمية", ensuring the full category phrase is stripped from
      // the description.
      for (final candidate in entry.value) {
        if (_containsPhrase(aliasText, candidate)) {
          if (hint == null || candidate.length > hint.length) {
            hint = candidate;
          }
        }
      }
      if (hint != null) {
        aliases.add((item: item, hint: hint));
        break;
      }
    }
  }
  if (aliases.isNotEmpty) {
    return (
      strategy: 'category_alias',
      matches: aliases.length,
      category: aliases.length == 1 ? aliases.single.item.category : null,
      matchedPhrase: aliases.length == 1 ? aliases.single.hint : null,
    );
  }

  // 2b. Bare "ابط"/"أبط" is a weak salary cue. It only applies when the parser
  // description is empty and the source contains no other meaningful token, so
  // "ابط الكورة" is never promoted to salary.
  if (_containsPhrase(aliasText, 'ابط') &&
      _meaningfulTokens(aliasText).isEmpty) {
    final salary = candidates
        .where((item) => _isSalaryTitle(item.title))
        .toList(growable: false);
    if (salary.isNotEmpty) {
      return (
        strategy: 'category_alias',
        matches: salary.length,
        category: salary.length == 1 ? salary.single.category : null,
        matchedPhrase: salary.length == 1 ? 'ابط' : null,
      );
    }
  }

  // 3. Conservative fuzzy fallback for likely transcription errors. Only
  // category-bearing words are compared, never amounts, currencies, dates,
  // action verbs, or the raw transcript.
  final fuzzy = _fuzzyMatch(text, candidates);
  if (fuzzy.category != null) {
    return (
      strategy: 'fuzzy_category',
      matches: 1,
      category: fuzzy.category,
      matchedPhrase: fuzzy.matchedPhrase,
    );
  }

  // 4. User-learned phrases. When the user manually assigns a category to a
  // phrase the app couldn't parse, we remember it and suggest it next time.
  // Exact match takes priority, then fuzzy with confidence resolution.
  if (learnedPhrases != null && learnedPhrases.isNotEmpty && text.isNotEmpty) {
    final learned = learnedPhrases.map(
      (k, v) => MapEntry(normalizeVoiceText(k), v),
    );
    // Exact match.
    if (learned.containsKey(text)) {
      final categoryId = learned[text]!;
      return (
        strategy: 'category_alias',
        matches: 1,
        category: categoryById?.call(categoryId),
        matchedPhrase: text,
      );
    }
    // Fuzzy match against learned phrases.
    final scored = <(String phrase, String categoryId, double score)>[];
    for (final entry in learned.entries) {
      final phrase = entry.key;
      if (phrase.isEmpty) continue;
      var score = text.similarityTo(phrase);
      for (final token in text.split(' ')) {
        if (token.isNotEmpty) {
          final tokenScore = token.similarityTo(phrase);
          if (tokenScore > score) score = tokenScore;
        }
      }
      if (score >= _fuzzyThreshold) {
        scored.add((phrase, entry.value, score));
      }
    }
    if (scored.isNotEmpty) {
      scored.sort((a, b) => b.$3.compareTo(a.$3));
      final best = scored.first;
      final close = scored
          .where((e) => best.$3 - e.$3 < _fuzzyMargin)
          .toList(growable: false);
      if (close.length == 1) {
        final categoryId = best.$2;
        return (
          strategy: 'category_alias',
          matches: 1,
          category: categoryById?.call(categoryId),
          matchedPhrase: best.$1,
        );
      }
    }
  }

  return (
    strategy: fuzzy.matches > 1
        ? 'ambiguous_fuzzy_category'
        : 'no_category_match',
    matches: fuzzy.matches,
    category: null,
    matchedPhrase: null,
  );
}
