import '../../../shared/utils/sms_text_normalizer.dart';
import 'voice_amount.dart';

enum VoiceWarning {
  unsupported,
  ambiguousAmount,
  ambiguousCurrency,
  ambiguousDate,
  unsupportedAccountMovement,
}

class VoiceDraft {
  const VoiceDraft({
    required this.income,
    required this.source,
    required this.description,
    required this.date,
    required this.warnings,
    this.amount,
    this.amountPhrase,
    this.currency,
  });

  final bool income;
  final String source;
  final String description;
  final DateTime date;
  final List<VoiceWarning> warnings;
  final VoiceAmount? amount;
  final String? amountPhrase;
  final String? currency;
}

typedef VoiceParseResult = ({
  String transcript,
  List<VoiceDraft> drafts,
  List<VoiceWarning> warnings,
});

typedef _Token = ({String word, int start, int end, bool joined});
typedef _Amount = ({
  int start,
  int end,
  VoiceAmount? value,
  String? currency,
  VoiceWarning? warning,
});

String normalizeVoiceText(String text) =>
    SmsTextNormalizer.normalizeForSearch(text).replaceAll('ئ', 'ي');

const _income = {
  'قبضت',
  'استلمت',
  'كسبت',
  'جالي',
  'جاليلي',
  'وصلني',
  'استلمنا',
  'قبضنا',
};
const _expense = {
  'صرفت',
  'دفعت',
  'اشتريت',
  'جبت',
  'طلبت',
  'دفيعت',
  'اشترينا',
  'دفعنا',
};
const _movements = {
  'حولت',
  'سحبت',
  'اودعت',
  'شحنت',
  'حطيت',
  'نقلت',
  'حولنا',
  'سحبنا',
  'هنحول',
  'هحول',
  'هنسحب',
  'سلفت',
  'استلفت',
  'اقترضت',
};
const _question = {'كام', 'كم', 'ازاي', 'ليه', '?', '؟'};
const _negation = {'ما', 'لم', 'مش', 'مفيش', 'لسه', 'لن', 'منفي', 'محصلش'};
const _future = {
  'بكره',
  'غدا',
  'هصرف',
  'هدفع',
  'هاشتري',
  'هقبض',
  'هجيب',
  'سوف',
};
const _punctuation = {'.', '!', '؛', '،', ',', ';', '?', '؟'};
const _dateWords = {
  'النهارده',
  'نهارده',
  'اليوم',
  'امبارح',
  'مبارح',
  'امس',
  'السبت',
  'الاحد',
  'الاتنين',
  'الثلاثاء',
  'التلات',
  'الاربعاء',
  'الاربع',
  'الخميس',
  'الجمعه',
};

VoiceParseResult parseVoiceTransactions(
  String transcript, {
  required DateTime now,
}) {
  final tokens = _tokenize(transcript);
  final drafts = <VoiceDraft>[];
  final warnings = <VoiceWarning>{};
  final today = DateTime(now.year, now.month, now.day);
  var sharedDate = today;
  String? sharedCurrency;

  var start = 0;
  while (start < tokens.length) {
    var end = start + 1;
    while (end < tokens.length && !_boundary(tokens, start, end)) {
      end++;
    }
    final part = tokens.sublist(start, end);
    final words = part.map((t) => t.word).toList();
    final action = words.indexWhere(
      (word) => _expense.contains(word) || _income.contains(word),
    );
    final salary = words.indexOf('نزل');
    final income = action >= 0
        ? _income.contains(words[action])
        : salary >= 0 &&
              words
                  .skip(salary + 1)
                  .any({'المرتب', 'راتبي', 'الراتب'}.contains);
    final hasAction = action >= 0 || income;
    final dates = _dates(words, today);
    final cueIndex = action >= 0 ? action : salary;
    final date = dates.firstOrNull?.value ?? sharedDate;
    if (dates.length == 1 &&
        dates.single.value != null &&
        (!hasAction || dates.single.start < cueIndex)) {
      sharedDate = date;
    }
    final movement =
        words.any(_movements.contains) ||
        words.contains('تحويل') &&
            (!income ||
                !words.contains('من') ||
                words.any(
                  {'للمحفظه', 'لحسابي', 'بين', 'حسابي', 'حساباتي'}.contains,
                ));
    final rejected =
        words.any(_question.contains) ||
        words.any(_future.contains) ||
        words.any(
          (word) => _negation.contains(word) || _isNegatedAction(word),
        ) ||
        words.any(
          {
            'عايز',
            'عاوزه',
            'ناوي',
            'مكنتش',
            'ماكنتش',
            'ماكانش',
            'لو',
            'لوكنت',
          }.contains,
        );
    if (movement) {
      warnings.add(VoiceWarning.unsupportedAccountMovement);
    } else if (rejected || !hasAction) {
      if (words.any((word) => !_punctuation.contains(word))) {
        warnings.add(VoiceWarning.unsupported);
      }
    } else {
      final found = _findAmounts(
        part,
        cueIndex + 1,
        dates
            .expand(
              (date) => Iterable<int>.generate(
                date.end - date.start,
                (i) => i + date.start,
              ),
            )
            .toSet(),
      );
      final correction = words.indexWhere({'قصدي', 'اقصد'}.contains);
      final before = found
          .where((a) => correction < 0 || a.start < correction)
          .toList();
      final after = found
          .where((a) => correction >= 0 && a.start > correction)
          .toList();
      var amounts = before;
      var correctionAmbiguous = false;
      if (correction >= 0) {
        if (after.length == 1 && before.length <= 1) {
          final corrected = after.single;
          amounts = [
            (
              start: corrected.start,
              end: corrected.end,
              value: corrected.value,
              currency: corrected.currency ?? before.firstOrNull?.currency,
              warning:
                  corrected.warning ??
                  (corrected.currency == null &&
                          before.firstOrNull?.warning ==
                              VoiceWarning.ambiguousCurrency
                      ? VoiceWarning.ambiguousCurrency
                      : null),
            ),
          ];
        } else {
          correctionAmbiguous = true;
        }
      }
      final currencies = amounts.map((a) => a.currency).nonNulls.toSet();
      final inheritedCurrency = currencies.length == 1
          ? currencies.single
          : sharedCurrency;
      if (currencies.length == 1) sharedCurrency = currencies.single;
      final dateAmbiguous =
          dates.any((d) => d.value == null) ||
          dates.map((d) => d.value).toSet().length > 1;
      final splits = <int>[];
      for (var i = 1; i < amounts.length; i++) {
        final previous = amounts[i - 1];
        final next = amounts[i];
        if (part[next.start].joined &&
            part
                .sublist(previous.end, next.start)
                .any(
                  (t) =>
                      !_punctuation.contains(t.word) &&
                      !_dateWords.contains(t.word) &&
                      !const {'و', 'من', 'في', 'على', 'مع'}.contains(t.word),
                )) {
          splits.add(next.start);
        }
      }
      final ambiguous =
          amounts.length > 1 && splits.length != amounts.length - 1;
      final draftCount = ambiguous || correctionAmbiguous
          ? 1
          : amounts.length.clamp(1, 20);
      for (var index = 0; index < draftCount; index++) {
        final from = index == 0 ? 0 : splits[index - 1];
        final to = index == splits.length || ambiguous || correctionAmbiguous
            ? part.length
            : splits[index];
        final chosen = amounts.elementAtOrNull(index);
        final issues = <VoiceWarning>{
          if (dateAmbiguous) VoiceWarning.ambiguousDate,
          if (chosen?.warning != null) chosen!.warning!,
          if (ambiguous || correctionAmbiguous) VoiceWarning.ambiguousAmount,
        };
        final keepDates = dates
            .where((d) => d.start >= from && d.start < to)
            .toList();
        final draftDate =
            keepDates.firstOrNull?.value ??
            (dates.length <= 1 ? date : sharedDate);
        final description = <String>[];
        for (var i = from; i < to; i++) {
          final token = part[i];
          if (i <= cueIndex ||
              (correction >= 0 &&
                  i >=
                      correction -
                          (correction > 0 && words[correction - 1] == 'لا'
                              ? 1
                              : 0)) ||
              _punctuation.contains(token.word) ||
              dates.any((d) => i >= d.start && i < d.end) ||
              found.any((a) => i >= a.start && i < a.end)) {
            continue;
          }
          if (token.word != 'و') {
            description.add(transcript.substring(token.start, token.end));
          }
        }
        drafts.add(
          VoiceDraft(
            income: income,
            source: transcript.substring(part[from].start, part[to - 1].end),
            description: description.join(' '),
            date: draftDate,
            warnings: issues.toList(),
            amount: ambiguous || correctionAmbiguous ? null : chosen?.value,
            amountPhrase: chosen == null
                ? null
                : transcript.substring(
                    part[chosen.start].start,
                    part[chosen.end - 1].end,
                  ),
            currency: chosen?.warning == VoiceWarning.ambiguousCurrency
                ? null
                : chosen?.currency ?? inheritedCurrency,
          ),
        );
      }
    }
    start = end;
  }
  return (
    transcript: transcript,
    drafts: List.unmodifiable(drafts),
    warnings: warnings.toList(),
  );
}

List<_Token> _tokenize(String transcript) {
  final tokens = <_Token>[];
  for (final match in RegExp(
    r'(?:[+\-−]\s*)?[0-9٠-٩۰-۹]+(?:[.,٫٬/\-][0-9٠-٩۰-۹]+)*|[\p{L}\p{M}]+|[.!,؛،;؟?]',
    unicode: true,
  ).allMatches(transcript)) {
    var word = normalizeVoiceText(match[0]!);
    if (match[0]!.contains(RegExp(r'[0-9٠-٩۰-۹]'))) {
      word = SmsTextNormalizer.normalizeDigits(match[0]!);
    } else if (_punctuation.contains(match[0])) {
      word = match[0]!;
    }
    var joined = false;
    if (word.length > 1 && word.startsWith('و')) {
      final rest = word.substring(1);
      if (isVoiceNumber(rest) ||
          _income.contains(rest) ||
          _expense.contains(rest) ||
          _movements.contains(rest) ||
          _future.contains(rest) ||
          _isNegatedAction(rest) ||
          _dateWords.contains(rest) ||
          rest == 'نزل') {
        word = rest;
        joined = true;
      }
    }
    if (word.length > 1 &&
        (word.startsWith('ب') || word.startsWith('ل')) &&
        isVoiceNumber(word.substring(1))) {
      word = word.substring(1);
    }
    if (word.isEmpty) continue;
    joined |= tokens.lastOrNull?.word == 'و';
    // The tokenizer separates a digit adjacent to a conjunction (و50).
    tokens.add((
      word: word,
      start: match.start,
      end: match.end,
      joined: joined,
    ));
  }
  return tokens;
}

bool _isNegatedAction(String word) {
  if (!word.endsWith('ش') || word.length < 4) return false;
  final stem = word.substring(word.startsWith('م') ? 1 : 0, word.length - 1);
  final action = stem.startsWith('ا') ? stem : 'ا$stem';
  return {
        _expense,
        _income,
        _movements,
      }.any((words) => words.contains(stem) || words.contains(action)) ||
      [
        'دفع',
        'صرف',
        'قبض',
        'حول',
        'سحب',
        'استلم',
        'شتري',
        'جبت',
      ].any(stem.startsWith);
}

bool _boundary(List<_Token> tokens, int start, int index) {
  final word = tokens[index].word;
  final previous = tokens[index - 1].word;
  if (const {'.', '!', ';', '؛', '?', '؟'}.contains(previous)) return true;
  if (_question.contains(word)) return false;
  if (_income.contains(word) ||
      _expense.contains(word) ||
      word == 'نزل' ||
      _movements.contains(word) ||
      _isNegatedAction(word) ||
      _future.contains(word) && word != 'بكره') {
    final afterEarlierAction = tokens
        .getRange(start, index)
        .any(
          (token) =>
              _income.contains(token.word) ||
              _expense.contains(token.word) ||
              _movements.contains(token.word) ||
              _future.contains(token.word) ||
              _isNegatedAction(token.word) ||
              token.word == 'نزل',
        );
    return afterEarlierAction &&
        !_negation.contains(previous) &&
        !const {
          'لو',
          'قصدي',
          'اقصد',
          'عايز',
          'عاوزه',
          'سوف',
        }.contains(previous);
  }
  return false;
}

typedef _DateMatch = ({int start, int end, DateTime? value});

List<_DateMatch> _dates(List<String> words, DateTime today) {
  final matches = <_DateMatch>[];
  const weekdays = {
    'السبت': DateTime.saturday,
    'الاحد': DateTime.sunday,
    'الاتنين': DateTime.monday,
    'الثلاثاء': DateTime.tuesday,
    'التلات': DateTime.tuesday,
    'الاربعاء': DateTime.wednesday,
    'الاربع': DateTime.wednesday,
    'الخميس': DateTime.thursday,
    'الجمعه': DateTime.friday,
  };
  DateTime ago(int days) => DateTime(today.year, today.month, today.day - days);
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    var end = i + 1;
    DateTime? result;
    if (const {'النهارده', 'نهارده', 'اليوم'}.contains(word)) {
      result = today;
    } else if (const {'امبارح', 'مبارح', 'امس'}.contains(word)) {
      final earlier = i > 0 && words[i - 1] == 'اول';
      matches.add((
        start: earlier ? i - 1 : i,
        end: end,
        value: ago(earlier ? 2 : 1),
      ));
      continue;
    } else if (weekdays.containsKey(word)) {
      final last =
          end < words.length &&
          {'اللي', 'الماضي', 'الفات'}.contains(words[end]);
      if (last) {
        end++;
        if (words[end - 1] == 'اللي' &&
            end < words.length &&
            words[end] == 'فات') {
          end++;
        }
        final distance = (today.weekday - weekdays[word]!) % 7;
        result = ago(distance == 0 ? 7 : distance);
      } else if (today.weekday == weekdays[word]) {
        result = today;
      }
    } else if (RegExp(r'^\d{1,4}[/\-]\d{1,2}([/\-]\d{2,4})?$').hasMatch(word)) {
      final parts = word.split(RegExp('[/\\-]')).map(int.parse).toList();
      final iso = word.startsWith(RegExp(r'^\d{4}-')) && parts.length == 3;
      final year = iso ? parts[0] : parts.elementAtOrNull(2) ?? today.year;
      final day = iso ? parts[2] : parts[0];
      final candidate = DateTime(year, parts[1], day);
      if (year >= 1900 &&
          candidate.month == parts[1] &&
          candidate.day == day &&
          !candidate.isAfter(today) &&
          (iso || day > 12 || day == parts[1])) {
        result = candidate;
      }
    } else {
      continue;
    }
    matches.add((start: i, end: end, value: result));
    i = end - 1;
  }
  return matches;
}

List<_Amount> _findAmounts(List<_Token> tokens, int start, Set<int> dates) {
  final results = <_Amount>[];
  var i = start;
  while (i < tokens.length) {
    if (dates.contains(i) || !isVoiceNumber(tokens[i].word)) {
      i++;
      continue;
    }
    final amount = _readAmount(tokens, i, dates);
    results.add(amount);
    i = amount.end;
  }
  return results;
}

_Amount _readAmount(List<_Token> tokens, int start, Set<int> dates) {
  var i = start;
  var total = 0;
  var group = 0;
  var last = 0;
  var ceiling = 1000000000;
  var lastScale = 1;
  var previousWasScale = false;
  VoiceAmount? exact;
  VoiceWarning? warning =
      start > 0 && const {'ناقص', 'سالب'}.contains(tokens[start - 1].word)
      ? VoiceWarning.ambiguousAmount
      : null;
  var knowsNumber = false;
  String? currency;
  String wordAt(int at) =>
      at < tokens.length && !dates.contains(at) ? tokens[at].word : '';
  bool joinedAt(int at) => at < tokens.length && tokens[at].joined;
  int next(int at) => wordAt(at) == 'و' ? at + 1 : at;

  while (isVoiceNumber(wordAt(i)) && !voiceFractions.containsKey(wordAt(i))) {
    final word = wordAt(i);
    final scale = voiceScales[word];
    final plain = voiceNumberWords[word];
    final decimal = plain == null && scale == null
        ? readVoiceDecimal(word)
        : null;
    if (scale == null && plain == null && decimal == null) {
      warning = VoiceWarning.ambiguousAmount;
      i++;
      break;
    }
    if (scale != null) {
      final multiplier = scale >= 1000000 ? 1000000 : 1000;
      if (multiplier >= ceiling ||
          exact != null ||
          group >= 1000 ||
          (scale != multiplier && group != 0)) {
        break;
      }
      total += group == 0 ? scale : group * multiplier;
      group = 0;
      last = 0;
      ceiling = multiplier;
      lastScale = multiplier;
      previousWasScale = true;
    } else if (decimal != null) {
      if (knowsNumber) break;
      if (decimal.decimals == 0 && voiceScales.containsKey(wordAt(i + 1))) {
        group = decimal.coefficient;
      } else {
        exact = decimal;
      }
      previousWasScale = false;
    } else if (plain! >= 1000) {
      if (ceiling <= 1000 || group != 0 || exact != null) break;
      total += plain;
      ceiling = lastScale = 1000;
      previousWasScale = true;
    } else {
      if (exact != null || last != 0 && !_canAdd(last, plain, joinedAt(i))) {
        break;
      }
      group += plain;
      last = plain;
      previousWasScale = false;
    }
    knowsNumber = true;
    i++;
    final lookahead = next(i);
    final following = wordAt(lookahead);
    if (!isVoiceNumber(following) || voiceFractions.containsKey(following)) {
      break;
    }
    if (lookahead != i &&
        !voiceScales.containsKey(following) &&
        !(voiceNumberWords[following] != null &&
            exact == null &&
            (last == 0 || _canAdd(last, voiceNumberWords[following]!, true)))) {
      break;
    }
    i = lookahead;
  }

  var unitSpoken = false;
  String? parseCurrency() {
    final word = wordAt(i);
    if (!isVoiceCurrency(word)) return null;
    unitSpoken = true;
    i++;
    final qualifier = wordAt(i);
    if (word == 'جنيه' && {'استرليني', 'استرلينيه'}.contains(qualifier)) {
      i++;
      return 'GBP';
    }
    if (word == 'جنيه' && qualifier == 'مصري') i++;
    if (word == 'دولار' || word == 'دولارات') {
      const dollarCodes = {
        'امريكي': 'USD',
        'امريكيه': 'USD',
        'كندي': 'CAD',
        'كنديه': 'CAD',
        'استرالي': 'AUD',
        'استراليه': 'AUD',
        'نيوزيلندي': 'NZD',
        'سنغافوري': 'SGD',
      };
      if (dollarCodes[qualifier] case final String code) {
        i++;
        return code;
      }
      if (const {
        'هونج',
        'هونغ',
        'تايواني',
        'جامايكي',
        'برمودي',
      }.contains(qualifier)) {
        i++;
        warning = VoiceWarning.ambiguousCurrency;
        return null;
      }
    }
    if (word == 'ريال' && qualifier == 'سعودي') {
      i++;
      return 'SAR';
    }
    if (word == 'درهم' && qualifier == 'اماراتي') {
      i++;
      return 'AED';
    }
    if (word == 'دينار' && qualifier == 'كويتي') {
      i++;
      return 'KWD';
    }
    final code = voiceCurrencies[word];
    if (code == null) warning = VoiceWarning.ambiguousCurrency;
    return code;
  }

  final piastres = {'قرش', 'قروش'}.contains(wordAt(i));
  currency = parseCurrency();
  final unitBeforeFraction = unitSpoken;
  var value = exact ?? (coefficient: total + group, decimals: 0);
  if (piastres) {
    if (value.decimals > 1) warning = VoiceWarning.ambiguousAmount;
    value = (coefficient: value.coefficient, decimals: value.decimals + 2);
  }
  final fractionIndex = next(i);
  final fraction = voiceFractions[wordAt(fractionIndex)];
  if (fraction != null &&
      (!knowsNumber || joinedAt(fractionIndex) || fractionIndex > i)) {
    i = fractionIndex + 1;
    if (!unitSpoken) currency = parseCurrency();
    if (fraction == 0 ||
        value.decimals > 0 ||
        value.coefficient >= 1000000000) {
      warning = VoiceWarning.ambiguousAmount;
    } else {
      final scale = !unitBeforeFraction && previousWasScale ? lastScale : 1;
      value = (
        coefficient: value.coefficient * 100 + fraction * scale,
        decimals: 2,
      );
    }
  }
  // Pounds followed by an explicitly denominated piastre complement.
  final coinStart = next(i);
  if (currency == 'EGP' &&
      !piastres &&
      unitBeforeFraction &&
      value.decimals == 0 &&
      joinedAt(coinStart) &&
      isVoiceNumber(wordAt(coinStart))) {
    var coinEnd = coinStart;
    while (coinEnd < tokens.length &&
        coinEnd - coinStart < 4 &&
        (isVoiceNumber(wordAt(coinEnd)) || wordAt(coinEnd) == 'و')) {
      coinEnd++;
    }
    if ({'قرش', 'قروش'}.contains(wordAt(coinEnd))) {
      final coin = _readAmount(tokens, coinStart, dates);
      if (coin.value == null ||
          coin.value!.decimals != 2 ||
          coin.value!.coefficient > 99) {
        warning = VoiceWarning.ambiguousAmount;
      } else {
        value = (
          coefficient: value.coefficient * 100 + coin.value!.coefficient,
          decimals: 2,
        );
      }
      i = coin.end;
    }
  }
  if (i <= start) i = start + 1;
  if (value.coefficient <= 0 || value.coefficient >= 1000000000000) {
    warning ??= VoiceWarning.ambiguousAmount;
  }
  return (
    start: start,
    end: i,
    value: warning == null ? value : null,
    currency: currency,
    warning: warning,
  );
}

bool _canAdd(int previous, int next, bool joined) {
  if (previous >= 100 && next < 100) return joined || previous % 100 == 0;
  if (!joined && previous < 10 && next == 10) return true;
  if (!joined) return false;
  return previous < 10 && next >= 20 && next % 10 == 0 && next < 100 ||
      previous >= 20 && previous < 100 && previous % 10 == 0 && next < 10;
}
