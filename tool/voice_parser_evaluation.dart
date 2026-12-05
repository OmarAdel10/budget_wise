// Standalone parser evaluation. Run with dart tool/voice_parser_evaluation.dart.
import 'dart:convert';
import 'dart:io';

import 'package:budget_wise/sst/data/parser/voice_amount.dart';
import 'package:budget_wise/sst/data/parser/voice_parser.dart';

typedef Case = ({String text, List<String> expected, VoiceWarning? warning});

final now = DateTime(2026, 12, 2);
const cases = <Case>[
  (text: 'صرفت مية جنيه أكل', expected: ['expense:100 EGP'], warning: null),
  (text: 'قبضت خمسة آلاف جنيه', expected: ['income:5000 EGP'], warning: null),
  (text: '22 مواصلات للمنصوره', expected: ['expense:22'], warning: null),
  (text: 'ميه مواصلات', expected: ['expense:100'], warning: null),
  (text: 'ميه أكل', expected: ['expense:100'], warning: null),
  (text: 'أبط خمس تلاف جنية', expected: ['income:5000 EGP'], warning: null),
  (text: 'قبضنا خمس تلاف', expected: ['income:5000'], warning: null),
  (text: '22 جنيه', expected: [], warning: VoiceWarning.unsupported),
  (text: 'صرفت مية وخمسين جنيه', expected: ['expense:150 EGP'], warning: null),
  (
    text: 'صرفت مية أكل وخمسين مواصلات',
    expected: ['expense:100', 'expense:50'],
    warning: null,
  ),
  (
    text: 'قبضت ألف وصرفت ميتين بنزين',
    expected: ['income:1000', 'expense:200'],
    warning: null,
  ),
  (
    text: 'امبارح صرفت مية أكل وخمسين بنزين',
    expected: ['expense:100@12-1', 'expense:50@12-1'],
    warning: null,
  ),
  (text: 'دفعت مية لا قصدي ميتين', expected: ['expense:200'], warning: null),
  (text: 'صرفت متين أكل', expected: ['expense:200'], warning: null),
  (
    text: 'دفعت مية جنيه لا قصدي ميتين',
    expected: ['expense:200 EGP'],
    warning: null,
  ),
  (text: 'مدفعتش الإيجار', expected: [], warning: VoiceWarning.unsupported),
  (text: 'هدفع ألف جنيه بكرة', expected: [], warning: VoiceWarning.unsupported),
  (text: 'دفعت فاتورة الكهربا', expected: ['expense:?'], warning: null),
  (
    text: 'حولت ألف من البنك للمحفظة',
    expected: [],
    warning: VoiceWarning.unsupportedAccountMovement,
  ),
  (text: 'صرفت كام الشهر ده؟', expected: [], warning: VoiceWarning.unsupported),
  (text: 'أنا رايح الجامعة', expected: [], warning: VoiceWarning.unsupported),
  (text: 'معايا خمسمية جنيه', expected: [], warning: VoiceWarning.unsupported),
  (
    text: 'دفعت فواتير الكهربا والميه 400 جنيه',
    expected: ['expense:400 EGP'],
    warning: null,
  ),
  (text: 'دفعت مية جنيه ونص', expected: ['expense:100.50 EGP'], warning: null),
  (text: 'دفعت ألفين ونص', expected: ['expense:2500.00'], warning: null),
  (text: 'دفعت خمسين قرش', expected: ['expense:0.50 EGP'], warning: null),
  (text: '', expected: [], warning: null),
  (
    text: 'اشتريت حاجة بـ١٬٢٣٤٫٥٠ جنيه',
    expected: ['expense:1234.50 EGP'],
    warning: null,
  ),
  (text: 'دفعت ۱۲٫۲۵ دولار', expected: ['expense:12.25 USD'], warning: null),
  (
    text: 'دفعت ألفين وربعمية وخمسين جنيه',
    expected: ['expense:2450 EGP'],
    warning: null,
  ),
  (
    text: 'صرفت مية جنيه أكل وخمسين جنيه مواصلات وقبضت خمسة آلاف جنيه',
    expected: ['expense:100 EGP', 'expense:50 EGP', 'income:5000 EGP'],
    warning: null,
  ),
  (text: 'نزل المرتب', expected: ['income:?'], warning: null),
  (
    text: 'دفعت -200 جنيه',
    expected: ['expense:? EGP'],
    warning: VoiceWarning.ambiguousAmount,
  ),
  (
    text: 'استلمت مبلغ ٣٠٠ ريال',
    expected: ['income:?'],
    warning: VoiceWarning.ambiguousCurrency,
  ),
  (
    text: 'جالي تحويل من خالد بخمسمية جنيه',
    expected: ['income:500 EGP'],
    warning: null,
  ),
  (
    text: 'جالي تحويل من حسابي للمحفظة',
    expected: [],
    warning: VoiceWarning.unsupportedAccountMovement,
  ),
  (
    text: 'أول امبارح جبت أكل بتلتمية جنيه',
    expected: ['expense:300 EGP@11-30'],
    warning: null,
  ),
  (
    text: 'دفعت 100 أكل و٥٠ مواصلات',
    expected: ['expense:100', 'expense:50'],
    warning: null,
  ),
  (
    text: 'دفعت ١٠٠ و٢٠٠',
    expected: ['expense:?'],
    warning: VoiceWarning.ambiguousAmount,
  ),
  (
    text: 'دفعت ٣٫١٤١٥ جنيه',
    expected: ['expense:? EGP'],
    warning: VoiceWarning.ambiguousAmount,
  ),
  (
    text: 'دفعت 200 جنيه يوم 25/11',
    expected: ['expense:200 EGP@11-25'],
    warning: null,
  ),
  (
    text: 'كنت عايز ادفع خمسمية جنيه',
    expected: [],
    warning: VoiceWarning.unsupported,
  ),
  (
    text: 'ما دفعتش الفاتورة واشتريت أكل بسبعتلاف',
    expected: ['expense:7000'],
    warning: VoiceWarning.unsupported,
  ),
  (
    text: 'دفعت ميتين جنيه ونص واشتريت 12 يورو',
    expected: ['expense:200.50 EGP', 'expense:12 EUR'],
    warning: null,
  ),
  (
    text: 'صرفت مليون ومية ألف جنيه',
    expected: ['expense:1100000 EGP'],
    warning: null,
  ),
  (
    text: 'دفعت 150 يوم 5/6',
    expected: ['expense:150'],
    warning: VoiceWarning.ambiguousDate,
  ),
  (
    text: 'دفعت مية جنيه وخمسين قرش',
    expected: ['expense:100.50 EGP'],
    warning: null,
  ),
  (
    text: 'دفعت 20 جنيه و50 جنيه',
    expected: ['expense:? EGP'],
    warning: VoiceWarning.ambiguousAmount,
  ),
  (
    text: 'دفعت - 100 جنيه',
    expected: ['expense:? EGP'],
    warning: VoiceWarning.ambiguousAmount,
  ),
  (
    text: 'دفعت سالب مية جنيه',
    expected: ['expense:? EGP'],
    warning: VoiceWarning.ambiguousAmount,
  ),
  (text: 'دفعت 100 دولار كندي', expected: ['expense:100 CAD'], warning: null),
  (
    text: 'دفعت 100 ريال قصدي 200',
    expected: ['expense:200'],
    warning: VoiceWarning.ambiguousCurrency,
  ),
  (
    text: 'دفعت 20 دولار وبعدها قبضت 100 ريال',
    expected: ['expense:20 USD', 'income:?'],
    warning: VoiceWarning.ambiguousCurrency,
  ),
  // Egyptian Arabic voice parser improvements: income cues and amount scales.
  (text: 'اخذت خمس تلاف جنيه', expected: ['income:5000 EGP'], warning: null),
  (text: 'مرتب خمس تلاف', expected: ['income:5000'], warning: null),
  (text: 'مرتب خمسة آلاف جنيه', expected: ['income:5000 EGP'], warning: null),
  (text: 'اخذت خمسة آلاف جنيه', expected: ['income:5000 EGP'], warning: null),
  // Income salary cues: incomplete (review drafts) and with amounts.
  (text: 'اخدت مرتب', expected: ['income:?'], warning: null),
  (text: 'اخدت المرتب', expected: ['income:?'], warning: null),
  (text: 'اخذت مرتب', expected: ['income:?'], warning: null),
  (text: 'اخذت المرتب', expected: ['income:?'], warning: null),
  (text: 'اخت المرتب', expected: ['income:?'], warning: null),
  (
    text: 'اخدت المرتب خمس تلاف جنيه',
    expected: ['income:5000 EGP'],
    warning: null,
  ),
  (
    text: 'اخذت المرتب خمس تلاف جنيه',
    expected: ['income:5000 EGP'],
    warning: null,
  ),
  (text: 'ابط مية جنيه', expected: ['income:100 EGP'], warning: null),
  (text: 'ابط خمسين', expected: ['income:50'], warning: null),
  // Conflicting salary + explicit expense cue: not silently saved.
  (text: 'دفعت مرتب خمس تلاف', expected: [], warning: VoiceWarning.unsupported),
  // Incomplete income / salary cues stay in review (amount unknown).
  (text: 'مرتب', expected: ['income:?'], warning: null),
  (text: 'اخذت', expected: ['income:?'], warning: null),
  (text: 'ابط', expected: ['income:?'], warning: null),
  // Negative / ambiguous controls.
  (text: 'مرتب بكرة', expected: [], warning: VoiceWarning.unsupported),
  (
    text: 'ما اخدتش خمس تلاف جنيه',
    expected: [],
    warning: VoiceWarning.unsupported,
  ),
  (text: 'مرتب لو', expected: [], warning: VoiceWarning.unsupported),
  // An amount with no income or expense cue is not a transaction.
  (text: 'خمس تلاف', expected: [], warning: VoiceWarning.unsupported),
  // Standard Arabic number spellings missing from the colloquial map.
  (text: 'صرفت ربعمائة ألف', expected: ['expense:400000'], warning: null),
  (text: 'صرفت ثلاثمائة جنيه', expected: ['expense:300 EGP'], warning: null),
  (text: 'صرفت خمسمائة', expected: ['expense:500'], warning: null),
  (text: 'صرفت ستمائة جنيه', expected: ['expense:600 EGP'], warning: null),
  (text: 'صرفت تسعمائة', expected: ['expense:900'], warning: null),
  // Multi-clause sentence with multiple amounts and categories under one verb.
  (
    text:
        'قبضت خمس تلاف دفعت متين بنزين تلتميه اكل ميه مواصلات 23 مواصلات المنصورة',
    expected: [
      'income:5000',
      'expense:200',
      'expense:300',
      'expense:100',
      'expense:23',
    ],
    warning: null,
  ),
];

void main() {
  var passed = 0;
  final rows = <Map<String, Object?>>[];
  for (final item in cases) {
    final result = parseVoiceTransactions(item.text, now: now);
    final current = DateTime(now.year, now.month, now.day);
    final actual = result.drafts.map((draft) {
      final type = draft.income ? 'income' : 'expense';
      final amount = draft.amount == null
          ? '?'
          : formatVoiceAmount(draft.amount!);
      final currency = draft.currency == null ? '' : ' ${draft.currency}';
      final date = draft.date == current
          ? ''
          : '@${draft.date.month}-${draft.date.day}';
      return '$type:$amount$currency$date';
    }).toList();
    final warnings = {
      ...result.warnings,
      ...result.drafts.expand((draft) => draft.warnings),
    };
    final success =
        jsonEncode(actual) == jsonEncode(item.expected) &&
        (item.warning == null
            ? warnings.isEmpty
            : warnings.contains(item.warning));
    if (success) passed++;
    rows.add({
      'transcript': item.text,
      'expected': item.expected,
      'actual': actual,
      'expectedWarning': item.warning?.name,
      'warnings': warnings.map((warning) => warning.name).toList(),
      'passed': success,
    });
  }
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert({
      'referenceDate': now.toIso8601String(),
      'passed': passed,
      'total': cases.length,
      'cases': rows,
    }),
  );
  if (passed != cases.length) exitCode = 1;
}
