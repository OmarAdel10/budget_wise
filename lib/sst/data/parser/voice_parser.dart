import '../diagnostics/voice_diagnostics.dart';
import '../service/stt_constants.dart';
import '../service/voice_number_match.dart';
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
    this.detachedCashCue,
    this.detachedCashUncertain = false,
  });

  final bool income;
  final String source;
  final String description;
  final DateTime date;
  final List<VoiceWarning> warnings;
  final VoiceAmount? amount;
  final String? amountPhrase;
  final String? currency;
  final String? detachedCashCue;
  final bool detachedCashUncertain;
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

const _income = {
  'قبضت',
  'ابط',
  'ابطت',
  'استلمت',
  'كسبت',
  'جالي',
  'جاليلي',
  'وصلني',
  'استلمنا',
  'قبضنا',
  'اخذت',
  'اخدت',
};
const _salary = {'مرتب', 'المرتب', 'راتب', 'الراتب', 'راتبي'};
const _expense = {
  'صرفت',
  'دفعت',
  'اشتريت',
  'جبت',
  'طلبت',
  'دفيعت',
  'اشترينا',
  'دفعنا',
  'صرفتهم',
  'دفعتهم',
  'سددت',
  'كلفني',
  'كلفتني',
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
const _conditional = {'لو', 'لوكنت', 'اذا', 'ان'};
const _adversative = {'بس', 'لكن', 'ولكن'};
const _frontedCues = {'صرفتهم', 'دفعتهم'};
const _implicitItems = {
  'الاكل',
  'الغدا',
  'العشا',
  'الفطار',
  'البنزين',
  'المواصلات',
};

const _expenseItems = <String>{
  'اكل',
  'أكل',
  'الغدا',
  'العشا',
  'الفطار',
  'البنزين',
  'بنزين',
  'المواصلات',
  'مواصلات',
  'فاتورة',
  'فواتير',
  'الكهربا',
  'الكهرباء',
  'الغاز',
  'الإيجار',
  'ايجار',
  'الايجار',
};
const _punctuation = {'.', '!', '؛', '،', ',', ';', '?', '؟'};
const voiceCashCues = {'كاش', 'نقدي', 'نقدا'};
const _contextualTwoHundred = {'متين', 'ومتين', 'بمتين', 'لمتين'};
const _amountSignWords = {'ناقص', 'سالب', 'بالسالب'};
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
  VoiceTrace? trace,
}) {
  final watch = trace != null && VoiceDiagnostics.performance
      ? (Stopwatch()..start())
      : null;
  final speechAllowed =
      trace != null &&
      (VoiceDiagnostics.transcripts || VoiceDiagnostics.finances) &&
      VoiceDiagnostics.permitsSpeech(transcript);
  final verbose = VoiceDiagnostics.verbose ? trace : null;
  trace?.event(
    'Parser',
    'parsing.started',
    fields: () => {'characters': transcript.length},
  );
  final tokens = _tokenize(transcript);
  verbose?.event(
    'Parser',
    'tokens.created',
    level: VoiceLogLevel.trace,
    fields: () => {
      'tokens': tokens.length,
      if (speechAllowed && VoiceDiagnostics.transcripts)
        'sequence': VoiceDiagnostics.safeSpeech(
          tokens.map((token) => token.word).join(' '),
          includeAmounts: VoiceDiagnostics.finances,
        ),
    },
  );
  if (VoiceDiagnostics.transcripts) {
    trace?.event(
      'Parser',
      'transcript.normalized',
      level: VoiceLogLevel.debug,
      fields: () => {
        'normalized': speechAllowed
            ? VoiceDiagnostics.safeSpeech(
                normalizeVoiceText(transcript),
                includeAmounts: VoiceDiagnostics.finances,
              )
            : '[redacted]',
      },
    );
  }
  final drafts = <VoiceDraft>[];
  final warnings = <VoiceWarning>{};
  final today = DateTime(now.year, now.month, now.day);
  var sharedDate = today;
  String? sharedCurrency;

  var start = 0;
  var clauseCount = 0;
  var rejectedCount = 0;
  while (start < tokens.length) {
    var end = start + 1;
    while (end < tokens.length && !_boundary(tokens, start, end)) {
      end++;
    }
    final clause = ++clauseCount;
    var nextStart = end;
    final part = tokens.sublist(start, end);
    final words = part.map((t) => t.word).toList();
    var action = words.indexWhere(
      (word) => _expense.contains(word) || _income.contains(word),
    );
    // An explicit item, a completed day and a price marked with ب can
    // describe a completed expense. Leave general price statements unsupported.
    final implicitPrice =
        action < 0 &&
        words.length == 5 &&
        _implicitItems.contains(words[0]) &&
        const {
          'النهارده',
          'نهارده',
          'امبارح',
          'مبارح',
          'امس',
        }.contains(words[1]) &&
        words[2] == 'كان' &&
        _hasPricePrefix(part[3], transcript) &&
        isVoiceCurrency(words[4]);
    if (implicitPrice) action = 2;
    final implicitCost =
        action == 1 && const {'كلفني', 'كلفتني'}.contains(words[action]);
    final salary = words.indexOf('نزل');
    final standaloneSalaryIndex = words.indexWhere(
      (word) => _salary.contains(word),
    );
    final standaloneSalary = standaloneSalaryIndex >= 0;
    final income = action >= 0
        ? _income.contains(words[action])
        : salary >= 0
        ? words.skip(salary + 1).any({'المرتب', 'راتبي', 'الراتب'}.contains)
        : standaloneSalary;
    // An explicit expense action alongside a salary cue is conflicting intent:
    // do not silently save either side; leave it for review.
    final conflictingSalary = action >= 0 && !income && standaloneSalary;
    // A bare amount followed by a known expense item is a common shorthand
    // ("22 مواصلات للمنصوره"). Only accept it when the amount leads the clause
    // and the item is known, so "22 جنيه" stays unsupported.
    final implicitExpense =
        action < 0 &&
        !income &&
        !standaloneSalary &&
        words.isNotEmpty &&
        isVoiceNumber(words.first) &&
        words.skip(1).any(_expenseItems.contains);
    if (implicitExpense) action = 0;
    final hasAction =
        (action >= 0 &&
            (!const {'كلفني', 'كلفتني'}.contains(words[action]) ||
                implicitCost)) ||
        income;
    final dates = _dates(words, today);
    final cueIndex = action >= 0
        ? action
        : salary >= 0
        ? salary
        : standaloneSalaryIndex;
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
    final question = words.any(_question.contains);
    final future = words.any(_future.contains);
    final negated = words.indexed.any((entry) {
      final (index, word) = entry;
      final missingAccountReference =
          index > cueIndex &&
          index >= 2 &&
          word == 'مش' &&
          words[index - 2] == 'من' &&
          words[index - 1] == 'حساب' &&
          words.elementAtOrNull(index + 1) == 'موجود';
      return !missingAccountReference &&
          (_negation.contains(word) || _isNegatedAction(word));
    });
    final hypothetical = words.any(
      {
        'عايز',
        'عاوزه',
        'ناوي',
        'مكنتش',
        'ماكنتش',
        'ماكانش',
        'هشتري',
        'هشتريها',
        ..._conditional,
      }.contains,
    );
    final rejected = question || future || negated || hypothetical;
    verbose?.event(
      'Parser',
      'clause.detected',
      level: VoiceLogLevel.trace,
      fields: () => {
        'clause': clause,
        'start_token': start,
        'end_token': end,
        'source_start': part.first.start,
        'source_end': part.last.end,
        'cue_index': cueIndex,
        'intent': hasAction ? (income ? 'income' : 'expense') : null,
        'movement': movement,
        'question': question,
        'negation': negated,
        'future': future,
        'hypothetical': hypothetical,
        'date_expressions': dates.length,
        'shared_date': dates.isEmpty || dates.first.start < cueIndex,
        if (speechAllowed && VoiceDiagnostics.finances)
          'date_matches': dates
              .map((match) => match.value?.toIso8601String())
              .toList(),
      },
    );
    if (movement) {
      rejectedCount++;
      trace?.event(
        'Parser',
        'clause.rejected',
        level: VoiceLogLevel.debug,
        reason: 'unsupported_internal_transfer_or_account_movement',
        fields: () => {'clause': clause},
      );
      warnings.add(VoiceWarning.unsupportedAccountMovement);
    } else if (rejected || !hasAction || conflictingSalary) {
      if (words.any((word) => !_punctuation.contains(word))) {
        rejectedCount++;
        trace?.event(
          'Parser',
          'clause.rejected',
          level: VoiceLogLevel.debug,
          reason: question
              ? 'question'
              : future
              ? 'future'
              : negated
              ? 'negated'
              : hypothetical
              ? 'hypothetical'
              : conflictingSalary
              ? 'conflicting_cues'
              : 'no_transaction_cue',
          fields: () => {'clause': clause},
        );
        warnings.add(VoiceWarning.unsupported);
      }
    } else {
      final dateIndices = {
        for (final date in dates)
          for (var index = date.start; index < date.end; index++) index,
      };
      final found = _findAmounts(
        part,
        implicitExpense ? 0 : cueIndex + 1,
        dateIndices,
      );
      var frontedAmbiguous = false;
      if (_frontedCues.contains(words[cueIndex]) && cueIndex > 0) {
        final leadingStart = dates.firstOrNull?.start == 0
            ? dates.first.end
            : 0;
        if (leadingStart < cueIndex && isVoiceNumber(words[leadingStart])) {
          final leading = _findAmounts(
            part.sublist(0, cueIndex),
            leadingStart,
            dateIndices,
          );
          if (leading.length == 1 &&
              leading.single.start == leadingStart &&
              leading.single.end == cueIndex &&
              leading.single.currency != null &&
              found.isEmpty) {
            found.add(leading.single);
          } else {
            frontedAmbiguous = leading.isNotEmpty;
          }
        }
      }
      verbose?.event(
        'Parser',
        'amount.candidates',
        level: VoiceLogLevel.trace,
        fields: () => {
          'clause': clause,
          'count': found.length,
          'spans': found.map((a) => [a.start, a.end]).toList(),
        },
      );
      if (verbose != null) {
        for (final amount in found) {
          verbose.event(
            'Parser',
            'amount.normalized',
            level: VoiceLogLevel.trace,
            fields: () => {
              'clause': clause,
              'start_token': amount.start,
              'end_token': amount.end,
              'rule': amount.end - amount.start > 1
                  ? 'compound_numeric_expression'
                  : 'single_numeric_expression',
              'valid': amount.value != null,
              'warning': amount.warning?.name,
              if (speechAllowed && VoiceDiagnostics.finances) ...{
                if (VoiceDiagnostics.transcripts)
                  'raw': VoiceDiagnostics.safeSpeech(
                    transcript.substring(
                      part[amount.start].start,
                      part[amount.end - 1].end,
                    ),
                    includeAmounts: true,
                  ),
                'coefficient': amount.value == null
                    ? null
                    : VoiceDiagnostics.safeMoney(amount.value!.coefficient),
                'scale': amount.value?.decimals,
                'currency': amount.currency,
              },
            },
          );
        }
      }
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
      if (correction >= 0) {
        trace?.event(
          'Parser',
          correctionAmbiguous ? 'correction.ambiguous' : 'correction.applied',
          level: VoiceLogLevel.debug,
          fields: () => {
            'clause': clause,
            'cue_index': correction,
            if (speechAllowed && VoiceDiagnostics.finances) ...{
              'previous_amount': VoiceDiagnostics.safeMoney(
                before.firstOrNull?.value?.coefficient ?? double.nan,
              ),
              'previous_scale': before.firstOrNull?.value?.decimals,
              'corrected_amount': VoiceDiagnostics.safeMoney(
                after.firstOrNull?.value?.coefficient ?? double.nan,
              ),
              'corrected_scale': after.firstOrNull?.value?.decimals,
            },
          },
        );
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
        final between = part.sublist(previous.end, next.start);
        // Split when a category word sits between amounts (e.g. "200 بنزين 300 مواصلات")
        // so each amount gets its own draft with its own category.
        final hasCategoryBetween = between.any(
          (t) =>
              _expenseItems.contains(t.word) || _implicitItems.contains(t.word),
        );
        final alreadyJoined =
            part[next.start].joined &&
            between.any(
              (t) =>
                  !_punctuation.contains(t.word) &&
                  !_dateWords.contains(t.word) &&
                  !const {'و', 'من', 'في', 'على', 'مع'}.contains(t.word),
            );
        if (hasCategoryBetween || alreadyJoined) {
          splits.add(next.start);
        }
        // Split when a splits-word (e.g. 'و', 'ثم', 'بعدها', 'كمان') sits
        // between amounts so each amount gets its own draft. But don't split
        // when the only word between amounts is 'و' (conjunction connecting
        // two amounts directly - that should remain ambiguous).
        final nonConnectorBetween = between.where(
          (t) =>
              !_punctuation.contains(t.word) &&
              !_dateWords.contains(t.word) &&
              !const {
                'و',
                'من',
                'في',
                'على',
                'مع',
                'كمان',
                'ثم',
                'بعدها',
              }.contains(t.word),
        );
        final hasMeaningfulSplit =
            between.any((t) => SttConstants.splitsWords.contains(t.word)) &&
            nonConnectorBetween.isNotEmpty;
        if (hasMeaningfulSplit && !splits.contains(next.start)) {
          splits.add(next.start);
        }
      }
      final ambiguous =
          frontedAmbiguous ||
          amounts.length > 1 && splits.length != amounts.length - 1;
      verbose?.event(
        'Parser',
        'segmentation.decided',
        level: VoiceLogLevel.trace,
        reason: ambiguous
            ? 'unresolved_amount_association'
            : splits.isNotEmpty
            ? 'joined_amount_after_context'
            : 'single_expression_or_compound_number',
        fields: () => {
          'clause': clause,
          'boundaries': splits,
          'amounts': amounts.length,
          'shared_currency_available': inheritedCurrency != null,
          'shared_date_available': !dateAmbiguous,
        },
      );
      final draftCount = ambiguous || correctionAmbiguous
          ? 1
          : amounts.length.clamp(1, 20);
      String? detachedCashCue;
      var detachedCashUncertain = false;
      if (!ambiguous &&
          !correctionAmbiguous &&
          amounts.singleOrNull?.value != null &&
          part.last.word == '.') {
        final cue = tokens.elementAtOrNull(end);
        final terminator = tokens.elementAtOrNull(end + 1);
        if (cue != null &&
            voiceCashCues.contains(cue.word) &&
            (terminator == null || terminator.word == '.')) {
          detachedCashCue = transcript.substring(cue.start, cue.end);
          nextStart = end + (terminator == null ? 1 : 2);
          if (nextStart < tokens.length) {
            var followingEnd = nextStart + 1;
            while (followingEnd < tokens.length &&
                !_boundary(tokens, nextStart, followingEnd)) {
              followingEnd++;
            }
            detachedCashUncertain =
                const {
                  'لا',
                  'او',
                  'قصدي',
                  'اقصد',
                  'مش',
                  'يمكن',
                }.contains(tokens[nextStart].word) ||
                !tokens
                    .getRange(nextStart, followingEnd)
                    .any(
                      (token) =>
                          _expense.contains(token.word) ||
                          _income.contains(token.word) ||
                          token.word == 'نزل',
                    );
          }
          trace?.event(
            'Parser',
            'funding.detached_cash_attached',
            fields: () => {
              'clause': clause,
              'source_start': cue.start,
              'source_end': cue.end,
              'uncertain': detachedCashUncertain,
            },
          );
        }
      }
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
          if ((i == cueIndex ||
                  i < cueIndex && !implicitPrice && !implicitCost) ||
              _adversative.contains(token.word) ||
              (token.word == 'بعدها' && i == to - 1) ||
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
        final draft = VoiceDraft(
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
          detachedCashCue: detachedCashCue,
          detachedCashUncertain: detachedCashUncertain,
        );
        drafts.add(draft);
        trace?.event(
          'Parser',
          'draft.derived',
          level: VoiceLogLevel.debug,
          fields: () => {
            'clause': clause,
            'draft_index': drafts.length - 1,
            'inherited_verb': index > 0,
            'type': income ? 'income' : 'expense',
            'has_amount': draft.amount != null,
            'warnings': draft.warnings.map((w) => w.name).toList(),
            'source_start': part[from].start,
            'source_end': part[to - 1].end,
            if (speechAllowed && VoiceDiagnostics.finances) ...{
              if (VoiceDiagnostics.transcripts)
                'source': VoiceDiagnostics.safeSpeech(
                  draft.source,
                  includeAmounts: true,
                ),
              if (VoiceDiagnostics.transcripts)
                'description': VoiceDiagnostics.safeSpeech(draft.description),
              if (VoiceDiagnostics.transcripts)
                'amount_expression': VoiceDiagnostics.safeSpeech(
                  draft.amountPhrase ?? '',
                  includeAmounts: true,
                ),
              'amount_coefficient': draft.amount == null
                  ? null
                  : VoiceDiagnostics.safeMoney(draft.amount!.coefficient),
              'amount_scale': draft.amount?.decimals,
              'currency': draft.currency,
              'date': draft.date.toIso8601String(),
            },
          },
        );
      }
    }
    start = nextStart;
  }
  if (trace != null) trace.rejectedClauses = rejectedCount;
  trace?.event(
    'Parser',
    'parsing.completed',
    fields: () => {
      'clauses': clauseCount,
      'rejected_clauses': rejectedCount,
      'drafts': drafts.length,
      'warnings': warnings.map((warning) => warning.name).toList(),
      if (watch != null) 'duration_us': watch.elapsedMicroseconds,
    },
  );
  return (
    transcript: transcript,
    drafts: List.unmodifiable(drafts),
    warnings: warnings.toList(),
  );
}

List<_Token> _tokenize(String transcript) {
  final tokens = <_Token>[];
  for (final match in RegExp(
    r'(?:[+\-−]\s*)?[0-9٠-٩۰-۹]+(?:[.,٫٬/\-][0-9٠-٩۰-۹]+)*'
    r'|[\p{L}\p{M}]+|[+\-−](?=\s*[\p{L}\p{M}])|[.!,؛،;؟?]',
    unicode: true,
  ).allMatches(transcript)) {
    var word = normalizeVoiceText(match[0]!);
    if (match[0]!.contains(RegExp(r'[0-9٠-٩۰-۹]'))) {
      word = SmsTextNormalizer.normalizeDigits(match[0]!);
    } else if (_punctuation.contains(match[0])) {
      word = match[0]!;
    } else if (const {'+', '-', '−'}.contains(match[0])) {
      word = 'سالب';
    }
    var joined = false;
    if (word.length > 1 && word.startsWith('و')) {
      final rest = word.substring(1);
      if (isVoiceNumber(rest) ||
          _income.contains(rest) ||
          _expense.contains(rest) ||
          _movements.contains(rest) ||
          _future.contains(rest) ||
          _adversative.contains(rest) ||
          _conditional.contains(rest) ||
          _isNegatedAction(rest) ||
          _dateWords.contains(rest) ||
          rest == 'نزل' ||
          _expenseItems.contains(rest) ||
          _implicitItems.contains(rest)) {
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
  // متين can also mean sturdy. Only normalize it in a number phrase ending
  // with a pound unit. Keep the original source span and conjunction.
  for (var i = tokens.length - 1; i >= 0; i--) {
    final token = tokens[i];
    if (voiceCurrencies[token.word] == 'EGP') {
    } else if (_contextualTwoHundred.contains(token.word)) {
      // Convert "متين" to "ميتين" (200) when used as a number word.
      // Convert when preceded by an action verb or number word ("ألف ومتين" =
      // 1200), or when followed by currency/category/"و"+number. Don't convert
      // when preceded by a non-verb/noun word (e.g. "كرسي متين" = sturdy chair,
      // not 200 riyals).
      // Look back through "و" tokens to find the real preceding word
      // (e.g. "ألف ومتين" → preceded by "ألف").
      int prevIdx = i - 1;
      while (prevIdx >= 0 && tokens[prevIdx].word == 'و') {
        prevIdx--;
      }
      final bool precededByNumber =
          prevIdx >= 0 && isVoiceNumber(tokens[prevIdx].word);
      final bool precededByAction =
          prevIdx >= 0 &&
          (_expense.contains(tokens[prevIdx].word) ||
              _income.contains(tokens[prevIdx].word) ||
              _movements.contains(tokens[prevIdx].word) ||
              tokens[prevIdx].word == 'سالب' ||
              tokens[prevIdx].word == 'بالسالب' ||
              tokens[prevIdx].word == '-' ||
              tokens[prevIdx].word == '−');
      final bool followedByCurrency =
          i + 1 < tokens.length &&
          voiceCurrencies.containsKey(tokens[i + 1].word);
      // Convert "متين" when followed by:
      // - "و" + number ("متين وخمسين" = 200 and 50, two separate amounts)
      // - category word ("متين بنزين" = 200 fuel)
      // - currency word ("متين جنيه" = 200 EGP)
      // but NOT when followed directly by a number word without "و"
      // ("متين خمسة" = ambiguous compound amount).
      final bool followedByWaAndNumber =
          (i + 2 < tokens.length &&
              tokens[i + 1].word == 'و' &&
              isVoiceNumber(tokens[i + 2].word)) ||
          (i + 1 < tokens.length &&
              tokens[i + 1].joined &&
              isVoiceNumber(tokens[i + 1].word));

      final bool followedByCategory =
          i + 1 < tokens.length &&
          (_expenseItems.contains(tokens[i + 1].word) ||
              _implicitItems.contains(tokens[i + 1].word));
      if ((precededByAction || precededByNumber) &&
          (followedByCurrency || followedByWaAndNumber || followedByCategory)) {
        tokens[i] = (
          word: 'ميتين',
          start: token.start,
          end: token.end,
          joined: token.joined || token.word == 'ومتين',
        );
      }
    }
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

bool _hasPricePrefix(_Token token, String transcript) =>
    isVoiceNumber(token.word) &&
    normalizeVoiceText(
      transcript.substring(token.start, token.end),
    ).startsWith('ب');

bool _boundary(List<_Token> tokens, int start, int index) {
  final word = tokens[index].word;
  final previous = tokens[index - 1].word;
  if (const {'.', '!', ';', '؛', '?', '؟'}.contains(previous)) return true;
  final prefix = tokens.getRange(start, index);
  if (prefix.any((token) => _conditional.contains(token.word))) return false;

  bool completed(String value) =>
      _income.contains(value) || _expense.contains(value) || value == 'نزل';
  if (_adversative.contains(word)) {
    return index + 1 < tokens.length &&
        completed(tokens[index + 1].word) &&
        prefix.any((token) => !_punctuation.contains(token.word));
  }
  if (completed(word) ||
      _movements.contains(word) ||
      _isNegatedAction(word) ||
      _future.contains(word) && word != 'بكره') {
    final afterEarlierAction = prefix.any(
      (token) =>
          completed(token.word) ||
          _movements.contains(token.word) ||
          _future.contains(token.word) ||
          _isNegatedAction(token.word),
    );
    return afterEarlierAction &&
        !_negation.contains(previous) &&
        !const {'قصدي', 'اقصد', 'عايز', 'عاوزه', 'سوف'}.contains(previous);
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
    } else if (word == 'يوم' && end < words.length) {
      final first = voiceNumberWords[words[end]] ?? int.tryParse(words[end]);
      if (first == null || first < 1) continue;
      var day = first;
      end++;
      if (first < 10 && end < words.length) {
        final tensAt = words[end] == 'و' ? end + 1 : end;
        final tens = voiceNumberWords[words.elementAtOrNull(tensAt)];
        if (tens == 20 ||
            tens == 30 ||
            (tens == 10 && tensAt == end && words[end] == 'عشر')) {
          day += tens!;
          end = tensAt + 1;
        }
      }
      if (words.elementAtOrNull(end) == 'الشهر') {
        end++;
        final qualifier = words.elementAtOrNull(end);
        final offset = switch (qualifier) {
          'ده' || 'الحالي' => 0,
          'الفات' || 'الماضي' => -1,
          'اللي' when words.elementAtOrNull(end + 1) == 'فات' => -1,
          _ => null,
        };
        if (offset != null) {
          end += qualifier == 'اللي' ? 2 : 1;
          if (day <= 31) {
            final month = DateTime(today.year, today.month + offset);
            final candidate = DateTime(month.year, month.month, day);
            if (candidate.month == month.month && !candidate.isAfter(today)) {
              result = candidate;
            }
          }
        }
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
    if (dates.contains(i)) {
      i++;
      continue;
    }
    if (!isVoiceNumber(tokens[i].word)) {
      // Conservative fuzzy fallback for transcription variants of number
      // words (e.g. "ربعمائة" when only colloquial spellings are in the map).
      final fuzzy = fuzzyVoiceNumber(tokens[i].word);
      if (fuzzy != null) {
        tokens[i] = (
          word: fuzzy,
          start: tokens[i].start,
          end: tokens[i].end,
          joined: tokens[i].joined,
        );
      } else {
        i++;
        continue;
      }
    }
    // تمن can mean either eight or the price of an item.
    if (tokens[i].word == 'تمن') {
      final following = tokens.elementAtOrNull(i + 1)?.word;
      final numericContinuation = tokens.elementAtOrNull(
        following == 'و' ? i + 2 : i + 1,
      );
      final tens = voiceNumberWords[numericContinuation?.word];
      if (!voiceScales.containsKey(following) &&
          (following == null || !isVoiceCurrency(following)) &&
          (tens == null ||
              tens < 20 ||
              tens > 90 ||
              tens % 10 != 0 ||
              numericContinuation?.joined != true)) {
        i++;
        continue;
      }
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
  final previous = start > 0 ? tokens[start - 1].word : null;
  final prefixIndex = previous == 'و' ? start - 2 : start - 1;
  final unnormalizedPrefix = prefixIndex >= 0 ? tokens[prefixIndex].word : null;
  VoiceWarning? warning =
      _amountSignWords.contains(previous) ||
          _contextualTwoHundred.contains(unnormalizedPrefix)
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
    if (_contextualTwoHundred.contains(following)) {
      warning = VoiceWarning.ambiguousAmount;
    }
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
  if (_amountSignWords.contains(wordAt(i))) {
    warning ??= VoiceWarning.ambiguousAmount;
  }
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
  if (previous >= 1000 && next >= 200 && next <= 900 && next % 100 == 0) {
    return joined;
  }
  if (!joined && previous < 10 && next == 10) return true;
  if (!joined) return false;
  return previous < 10 && next >= 20 && next % 10 == 0 && next < 100 ||
      previous >= 20 && previous < 100 && previous % 10 == 0 && next < 10;
}
