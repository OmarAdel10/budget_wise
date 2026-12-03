import '../parser/voice_parser.dart';

typedef VoiceCategoryCandidate<T> = ({T category, String title});

const _aliases = {
  ['food', 'food & dining', 'أكل', 'طعام', 'مطاعم']: [
    'أكل',
    'الأكل',
    'للأكل',
    'بيتزا',
    'مطعم',
    'ساندوتش',
  ],
  ['transportation', 'transport', 'مواصلات', 'النقل']: [
    'مواصلات',
    'أوبر',
    'بنزين',
    'تاكسي',
    'مترو',
  ],
  ['salary', 'المرتب', 'راتب']: ['المرتب', 'الراتب', 'راتبي'],
  ['utilities', 'bills', 'فواتير']: [
    'الكهربا',
    'الكهرباء',
    'الغاز',
    'فاتورة',
    'فواتير',
  ],
  ['rent', 'إيجار']: ['الإيجار', 'إيجار'],
};

bool _containsPhrase(String text, String phrase) {
  final normalized = normalizeVoiceText(phrase);
  return normalized.isNotEmpty && ' $text '.contains(' $normalized ');
}

({String strategy, int matches, T? category}) matchVoiceCategory<T>({
  required String description,
  required List<VoiceCategoryCandidate<T>> candidates,
}) {
  final text = normalizeVoiceText(description);
  final named = candidates
      .where((item) => _containsPhrase(text, item.title))
      .toList();
  if (named.isNotEmpty) {
    return (
      strategy: 'exact_category_phrase',
      matches: named.length,
      category: named.length == 1 ? named.single.category : null,
    );
  }

  final matches = candidates.where((item) {
    final title = normalizeVoiceText(item.title);
    return _aliases.entries.any(
      (entry) =>
          entry.key.any((label) => normalizeVoiceText(label) == title) &&
          entry.value.any((hint) => _containsPhrase(text, hint)),
    );
  }).toList();
  return (
    strategy: 'category_alias',
    matches: matches.length,
    category: matches.length == 1 ? matches.single.category : null,
  );
}
