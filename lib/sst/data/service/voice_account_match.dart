import 'package:string_similarity/string_similarity.dart';

import '../../../accounts/data/data_source/account_constants.dart';
import '../parser/voice_amount.dart';
import '../parser/voice_parser.dart';

typedef VoiceAccountCandidate<T> = ({
  T account,
  String title,
  String kind,
  String currency,
  bool isDefault,
  String? bank,
  String? walletProvider,
});

const _walletAliases = {
  'vodafone': ['فودافون كاش', 'ڤودافون كاش', 'محفظة فودافون', 'محفظة ڤودافون'],
  'orange': ['أورنج كاش', 'أورانج كاش', 'محفظة أورنج', 'محفظة أورانج'],
  'etisalat': ['اتصالات كاش', 'إي آند كاش', 'محفظة اتصالات'],
  'we': ['وي باي', 'وي كاش', 'محفظة وي'],
};

/// Words that describe the transaction rather than an account name. Fuzzy
/// matching must not treat these as account evidence.
const _accountFuzzyIgnored = <String>{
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
  'من',
  'علي',
  'في',
  'مع',
  'عشان',
  'مقابل',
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

const _fuzzyThreshold = 0.86;
const _fuzzyMargin = 0.08;

bool _phrase(String text, String label) {
  final normalized = normalizeVoiceText(label);
  return normalized.isNotEmpty && ' $text '.contains(' $normalized ');
}

String? _providerId(String? label) {
  if (label == null) return null;
  final normalized = normalizeVoiceText(label);
  for (final entry in AccountConstants.walletProviders.entries) {
    if (normalizeVoiceText(entry.key) == normalized ||
        entry.value == normalized ||
        _walletAliases[entry.value]!.any(
          (alias) => normalizeVoiceText(alias) == normalized,
        )) {
      return entry.value;
    }
  }
  return null;
}

List<String> _accountTokens(String text, Set<String> genericLabels) {
  return text
      .split(' ')
      .where((word) => word.length >= 3)
      .where((word) => !genericLabels.contains(word))
      .where((word) => !_accountFuzzyIgnored.contains(word))
      .where((word) => !isVoiceNumber(word))
      .where((word) => !isVoiceCurrency(word))
      .toList(growable: false);
}

double _accountNameScore({
  required String referencePhrase,
  required List<String> referenceTokens,
  required String normalizedName,
  required List<String> nameTokens,
}) {
  var score = referencePhrase.similarityTo(normalizedName);
  for (final reference in referenceTokens) {
    final fullScore = reference.similarityTo(normalizedName);
    if (fullScore > score) score = fullScore;
    for (final name in nameTokens) {
      final tokenScore = reference.similarityTo(name);
      if (tokenScore > score) score = tokenScore;
    }
  }
  return score;
}

({int matches, VoiceAccountCandidate<T>? item}) _fuzzyAccountMatch<T>({
  required String reference,
  required List<VoiceAccountCandidate<T>> candidates,
  required Set<String> genericLabels,
}) {
  final referenceTokens = _accountTokens(reference, genericLabels);
  if (referenceTokens.isEmpty) return (matches: 0, item: null);
  final referencePhrase = referenceTokens.join(' ');

  final scored = <({VoiceAccountCandidate<T> item, double score})>[];
  for (final item in candidates) {
    var itemScore = 0.0;
    for (final name in [item.title, item.bank].nonNulls) {
      final normalized = normalizeVoiceText(name);
      if (normalized.isEmpty ||
          genericLabels.contains(normalized) ||
          _accountFuzzyIgnored.contains(normalized)) {
        continue;
      }
      final nameTokens = _accountTokens(normalized, genericLabels);
      final score = _accountNameScore(
        referencePhrase: referencePhrase,
        referenceTokens: referenceTokens,
        normalizedName: normalized,
        nameTokens: nameTokens,
      );
      if (score > itemScore) itemScore = score;
    }
    if (itemScore >= _fuzzyThreshold) {
      scored.add((item: item, score: itemScore));
    }
  }

  if (scored.isEmpty) return (matches: 0, item: null);
  scored.sort((a, b) => b.score.compareTo(a.score));
  final best = scored.first;
  final close = scored
      .where((entry) => best.score - entry.score < _fuzzyMargin)
      .toList(growable: false);
  if (close.length != 1) return (matches: close.length, item: null);
  return (matches: 1, item: best.item);
}

({String strategy, int matches, T? account}) matchVoiceAccount<T>({
  required String text,
  required String? currency,
  required List<VoiceAccountCandidate<T>> candidates,
  bool hasDetachedCashCue = false,
  bool detachedCashUncertain = false,
}) {
  final spoken = normalizeVoiceText(text);
  final explicitSource = RegExp(
    r'(?:^| )من ((?:حساب(?:ي)?|الحساب|بطاقه|البطاقه|بنك|البنك|محفظه|المحفظه|محفظتي|الفيزا|الكارت|فيزا|كارت|فودافون|ڤودافون|اورنج|اورانج|اتصالات|وي)(?= |$).*?)(?= (?:علي|عشان|مقابل) |$)',
  ).firstMatch(spoken);
  final fundingText = explicitSource?.group(1) ?? spoken;
  ({String strategy, int matches, T? account}) result(
    String strategy,
    Iterable<VoiceAccountCandidate<T>> options,
  ) {
    final matches = options.toList();
    return (
      strategy: strategy,
      matches: matches.length,
      account: matches.length == 1 ? matches.single.account : null,
    );
  }

  if (detachedCashUncertain) return result('ambiguous_detached_funding', []);

  final providers = {
    for (final entry in AccountConstants.walletProviders.entries)
      if ([
        entry.key,
        ..._walletAliases[entry.value]!,
      ].any((label) => _phrase(fundingText, label)))
        entry.value,
  };
  if (providers.length > 1) {
    return (
      strategy: 'ambiguous_wallet_provider',
      matches: providers.length,
      account: null,
    );
  }
  if (providers.isNotEmpty) {
    if (hasDetachedCashCue) return result('conflicting_funding_cues', []);
    return result(
      'explicit_wallet_provider',
      candidates.where(
        (item) =>
            item.kind == 'wallet' &&
            _providerId(item.walletProvider) == providers.single,
      ),
    );
  }

  final aliases = {
    for (final cue in voiceCashCues) cue: 'cash',
    'البنك': 'card',
    'بنك': 'card',
    'الفيزا': 'card',
    'فيزا': 'card',
    'الكارت': 'card',
    'كارت': 'card',
    'ميزه': 'card',
    'المحفظه': 'wallet',
    'محفظه': 'wallet',
    'محفظتي': 'wallet',
  };
  final explicitStart = RegExp(
    r'(?:^| )(?:من |علي |في )?(?:حساب(?:ي)?|الحساب|اكونت|بطاقه|البطاقه|بنك|البنك|محفظه|المحفظه|محفظتي|الفيزا|الكارت|فيزا|كارت)(?= |$)',
  ).firstMatch(fundingText);
  final reference = explicitStart == null
      ? fundingText
      : fundingText.substring(explicitStart.start).trim();
  final genericLabels = {
    ...aliases.keys,
    'حساب',
    'الحساب',
    'حسابي',
    'اكونت',
    'بطاقه',
    'البطاقه',
  };
  final named = candidates
      .where(
        (item) => [item.title, item.bank].nonNulls.any(
          (name) =>
              !genericLabels.contains(normalizeVoiceText(name)) &&
              _phrase(reference, name),
        ),
      )
      .toList();
  if (named.isNotEmpty) {
    if (!hasDetachedCashCue) return result('exact_account_phrase', named);
    if (named.any((item) => item.kind != 'cash')) {
      return result('conflicting_funding_cues', []);
    }
  }

  // 3. Conservative fuzzy fallback. It only runs when the speaker explicitly
  // named an account source and no exact account or bank name matched. This
  // keeps arbitrary transcript text out of account matching.
  if (explicitStart != null && named.isEmpty) {
    final fuzzy = _fuzzyAccountMatch(
      reference: reference,
      candidates: candidates
          .where((item) => currency == null || item.currency == currency)
          .toList(growable: false),
      genericLabels: genericLabels,
    );
    final item = fuzzy.item;
    if (item != null) {
      if (hasDetachedCashCue && item.kind != 'cash') {
        return result('conflicting_funding_cues', []);
      }
      return result('fuzzy_account_phrase', [item]);
    }
    if (fuzzy.matches > 1) {
      return (
        strategy: 'ambiguous_fuzzy_account',
        matches: fuzzy.matches,
        account: null,
      );
    }
  }

  final words = fundingText.split(' ');
  final types = <String>{if (hasDetachedCashCue) 'cash'};
  for (var index = 0; index < words.length; index++) {
    final word = words[index];
    if (hasDetachedCashCue && word.startsWith('ب')) {
      final alias = word.substring(1);
      if (const {'card', 'wallet'}.contains(aliases[alias]) ||
          const {'بطاقه', 'البطاقه'}.contains(alias)) {
        return result('conflicting_funding_cues', []);
      }
    }
    final type = aliases[word];
    if (const {
      'حساب',
      'الحساب',
      'حسابي',
      'اكونت',
      'بطاقه',
      'البطاقه',
    }.contains(word)) {
      final next = words.elementAtOrNull(index + 1);
      final reference = '${words.skip(index).join(' ')} ';
      final tail = '${words.skip(index + 1).join(' ')} ';
      if (!aliases.containsKey(next) &&
          !named.any(
            (item) => [item.title, item.bank].nonNulls.any((label) {
              final name = normalizeVoiceText(label);
              return !genericLabels.contains(name) &&
                  (reference.startsWith('$name ') || tail.startsWith('$name '));
            }),
          )) {
        return result('explicit_account_unresolved', []);
      }
    }
    if (type == null) continue;
    if (type != 'cash') {
      if (hasDetachedCashCue) return result('conflicting_funding_cues', []);
      final next = words.elementAtOrNull(index + 1);
      if (next != null &&
          !const {'و', 'عشان', 'علي', 'في', 'مع', 'لما'}.contains(next)) {
        return result('explicit_account_unresolved', []);
      }
    }
    types.add(type);
  }
  if (named.isNotEmpty) {
    return result(
      'exact_account_phrase',
      named.where((item) => currency == null || item.currency == currency),
    );
  }
  if (types.length > 1) {
    return (
      strategy: 'ambiguous_account_type',
      matches: types.length,
      account: null,
    );
  }
  if (types.isNotEmpty) {
    return result(
      hasDetachedCashCue ? 'detached_cash_cue' : 'account_type_alias',
      candidates.where(
        (item) =>
            types.contains(item.kind) &&
            (currency == null || item.currency == currency),
      ),
    );
  }
  final eligible = candidates
      .where((item) => currency == null || item.currency == currency)
      .toList();
  final defaults = eligible.where((item) => item.isDefault).toList();
  if (defaults.length == 1) {
    return result('default_account', defaults);
  }
  if (currency != null && eligible.length > 1) {
    final cash = eligible.where((item) => item.kind == 'cash').toList();
    if (cash.length == 1) {
      return result('only_currency_eligible_account', cash);
    }
    return (
      strategy: 'ambiguous_currency_account',
      matches: cash.length > 1 ? cash.length : eligible.length,
      account: null,
    );
  }
  return result('only_currency_eligible_account', eligible);
}
