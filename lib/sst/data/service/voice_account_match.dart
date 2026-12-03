import '../../../accounts/data/data_source/account_constants.dart';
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
            (!hasDetachedCashCue ||
                currency == null ||
                item.currency == currency),
      ),
    );
  }
  final eligible = candidates
      .where((item) => currency == null || item.currency == currency)
      .toList();
  final defaults = eligible.where((item) => item.isDefault).toList();
  return defaults.length == 1
      ? result('default_account', defaults)
      : result('only_currency_eligible_account', eligible);
}
