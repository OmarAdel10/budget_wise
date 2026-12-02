// Standalone review fixtures. Expectations were recorded before parser edits.
import 'dart:convert';
import 'dart:io';

import 'package:budget_wise/sst/data/parser/voice_amount.dart';
import 'package:budget_wise/sst/data/parser/voice_parser.dart';
import 'package:budget_wise/sst/data/service/voice_account_match.dart';

const cases = <(String, String, List<String>, String?)>[
  ('P1a', 'صرفت أربعمية جنيه للبقالة', ['expense:400 EGP'], null),
  ('P1b', 'صرفت اربعمية جنيه للسوبرماركت', ['expense:400 EGP'], null),
  ('P1c', 'اشتريت برُبعمية جنيه', ['expense:400 EGP'], null),
  ('P1d', 'سددت تمنمية جنيه', ['expense:800 EGP'], null),
  ('P1e', 'اشتريت بتمانمية جنيه', ['expense:800 EGP'], null),
  ('P1f', 'دفعت ثمانمئة جنيه', ['expense:800 EGP'], null),
  ('P1g', 'صرفت ثلاثمئة جنيه', ['expense:300 EGP'], null),
  ('P1h', 'دفعت مئتان جنيه', ['expense:200 EGP'], null),
  ('P1i', 'قبضت ثلاثة آلاف وثلاثمئة جنيه', ['income:3300 EGP'], null),
  ('P1j', 'قبضت تمن تلاف وخمسين جنيه', ['income:8050 EGP'], null),
  ('P2a', 'ميتين جنيه صرفتهم على الأكل', ['expense:200 EGP'], null),
  ('P2b', 'مية جنيه دفعتهم مواصلات', ['expense:100 EGP'], null),
  ('P2c', 'كان معايا ميتين جنيه دفعتهم بنزين', ['expense:?'], null),
  ('P2d', 'مية جنيه وميتين جنيه دفعتهم أكل', ['expense:?'], 'ambiguousAmount'),
  ('P3a', 'البنزين كلفني تلتمية جنيه', ['expense:300 EGP'], null),
  ('P3b', 'الأكل النهارده كان بمية جنيه', ['expense:100 EGP'], null),
  ('P3c', 'الأكل ممكن يكلفني مية جنيه', [], 'unsupported'),
  ('P3d', 'سعر البنزين تلتمية جنيه', [], 'unsupported'),
  ('P4a', 'دفعت يوم خمسة الشهر ده ميتين جنيه', ['expense:200 EGP@12-5'], null),
  (
    'P4b',
    'صرفت يوم خمسة وعشرين الشهر اللي فات تسعين جنيه',
    ['expense:90 EGP@11-25'],
    null,
  ),
  (
    'P4c',
    'دفعت يوم واحد وثلاثين الشهر اللي فات سبعين جنيه',
    ['expense:70 EGP'],
    'ambiguousDate',
  ),
  ('P4d', 'اشتريت يوم سبعة بمية جنيه', ['expense:100 EGP'], 'ambiguousDate'),
  (
    'P5a',
    'كنت هشتري حاجة بس اشتريت غيرها بمية',
    ['expense:100'],
    'unsupported',
  ),
  (
    'P5b',
    'مدفعتش الإيجار بس دفعت الكهربا بمية',
    ['expense:100'],
    'unsupported',
  ),
  ('P5c', 'كنت ناوي أصرف ميتين لكن صرفت خمسين', ['expense:50'], 'unsupported'),
  ('P5d', 'لو صرفت مية جنيه الأكل هيكفيني', [], 'unsupported'),
  ('P5e', 'لو صرفت مية بس دفعت خمسين هيفضل كام', [], 'unsupported'),
  (
    'P5f',
    'دفعت مية أكل لكن قبضت ألف جنيه',
    ['expense:100', 'income:1000 EGP'],
    null,
  ),
  (
    'P5g',
    'اشتريت لبن بمية جنيه لا قصدي خمسة وتمانين',
    ['expense:85 EGP'],
    null,
  ),
  (
    'P5h',
    'نقلت ستين جنيه من المحفظة لحساب البنك',
    [],
    'unsupportedAccountMovement',
  ),
  ('U4a', 'دفعت 40 جنيه من حساب بنك الغريب', ['expense:40 EGP'], null),
  ('U4b', 'دفعت 60 جنيه من محفظة أورنج كاش', ['expense:60 EGP'], null),
];

// Added after the dry source review to reproduce the follow-up findings.
const followupCases = <(String, String, List<String>, String?)>[
  ('R1', 'دفعت تمن الأكل', ['expense:?'], null),
  ('R2', 'دفعت تمن جنيه', ['expense:8 EGP'], null),
  ('R3', 'دفعت تمن وعشرين جنيه', ['expense:28 EGP'], null),
  ('R4', 'دفعت ميتين من حساب مش موجود', ['expense:200'], null),
];

void main() {
  final now = DateTime(2026, 12, 20);
  var passed = 0;
  for (final (id, text, expected, warning) in [...cases, ...followupCases]) {
    final parsed = parseVoiceTransactions(text, now: now);
    final actual = parsed.drafts.map((draft) {
      final amount = draft.amount == null
          ? '?'
          : formatVoiceAmount(draft.amount!);
      final currency = draft.currency == null ? '' : ' ${draft.currency}';
      final date = draft.date == now
          ? ''
          : '@${draft.date.month}-${draft.date.day}';
      return '${draft.income ? 'income' : 'expense'}:$amount$currency$date';
    }).toList();
    final warnings = {
      ...parsed.warnings.map((w) => w.name),
      ...parsed.drafts.expand((draft) => draft.warnings.map((w) => w.name)),
    };
    final ok =
        jsonEncode(actual) == jsonEncode(expected) &&
        (warning == null
            ? warnings.isEmpty
            : warnings.length == 1 && warnings.contains(warning));
    if (ok) passed++;
    stdout.writeln(
      jsonEncode({
        'case': id,
        'text': text,
        'expected': expected,
        'expected_warning': warning,
        'actual': actual,
        'warnings': warnings.toList(),
        'passed': ok,
      }),
    );
  }
  final total = cases.length + followupCases.length;
  final accountsPassed = evaluateAccounts();
  stdout.writeln(
    'parser $passed/$total, account matching $accountsPassed/${accountCases.length}',
  );
  if (passed != total || accountsPassed != accountCases.length) {
    exitCode = 1;
  }
}

VoiceAccountCandidate<String> account(
  String id,
  String title,
  String kind, {
  String currency = 'EGP',
  bool isDefault = false,
  String? bank,
  String? provider,
}) => (
  account: id,
  title: title,
  kind: kind,
  currency: currency,
  isDefault: isDefault,
  bank: bank,
  walletProvider: provider,
);

final _cash = account('cash', 'مصروف الجيب', 'cash', isDefault: true);
final _vodafone = account(
  'vodafone',
  'محفظتي الأولى',
  'wallet',
  provider: 'Vodafone Cash',
);
final _vodafone2 = account(
  'vodafone2',
  'محفظتي الثانية',
  'wallet',
  provider: 'vodafone',
);
final _orange = account(
  'orange',
  'محفظة مشتريات',
  'wallet',
  provider: 'orange',
);
final _bank = account('bank', 'بطاقتي الأساسية', 'card', bank: 'البنك الأهلي');
final _usd = account('usd', 'حساب السفر', 'card', currency: 'USD');
final accountCases =
    <
      (
        String,
        String,
        String?,
        List<VoiceAccountCandidate<String>>,
        String?,
        String,
      )
    >[
      (
        'U4-1',
        'صرفت مية جنيه أكل',
        'EGP',
        [_cash, _vodafone],
        'cash',
        'default_account',
      ),
      (
        'U4-2',
        'صرفت مية جنيه كاش',
        'EGP',
        [_cash, _vodafone],
        'cash',
        'account_type_alias',
      ),
      (
        'U4-3',
        'صرفت مية جنيه من فودافون كاش',
        'EGP',
        [_cash, _vodafone, _orange],
        'vodafone',
        'explicit_wallet_provider',
      ),
      (
        'U4-4',
        'دفعت ميتين من حساب البنك الأهلي',
        null,
        [_cash, _bank],
        'bank',
        'exact_account_phrase',
      ),
      (
        'U4-5',
        'دفعت ميتين من حساب مش موجود',
        null,
        [_cash, _bank],
        null,
        'explicit_account_unresolved',
      ),
      (
        'U4-6',
        'صرفت خمسين من المحفظة',
        null,
        [_cash, _vodafone],
        'vodafone',
        'account_type_alias',
      ),
      (
        'U4-7',
        'صرفنا خمسين من المحفظة',
        null,
        [_cash, _vodafone, _orange],
        null,
        'account_type_alias',
      ),
      (
        'U4-8',
        'دفعت خمسين من محفظة أورنج كاش',
        'EGP',
        [_cash, _vodafone],
        null,
        'explicit_wallet_provider',
      ),
      (
        'U4-9',
        'دفعت من فودافون كاش',
        null,
        [_vodafone, _vodafone2],
        null,
        'explicit_wallet_provider',
      ),
      (
        'U4-10',
        'دفعت خمسين جنيه من حساب السفر',
        'EGP',
        [_cash, _usd],
        'usd',
        'exact_account_phrase',
      ),
      (
        'U4-11',
        'دفعت خمسين من حساب البنك الغريب',
        'EGP',
        [_cash, _bank],
        null,
        'explicit_account_unresolved',
      ),
      (
        'U4-12',
        'جبت أكل من السوبرماركت',
        'EGP',
        [_cash, _bank],
        'cash',
        'default_account',
      ),
      (
        'U4-13',
        'دفعت 50 جنيه من حساب السفر على شحن فودافون كاش',
        'EGP',
        [_cash, _usd, _vodafone],
        'usd',
        'exact_account_phrase',
      ),
    ];

int evaluateAccounts() {
  var passed = 0;
  for (final (id, text, currency, options, expected, strategy)
      in accountCases) {
    final actual = matchVoiceAccount(
      text: text,
      currency: currency,
      candidates: options,
    );
    final candidate = options
        .where((item) => item.account == actual.account)
        .firstOrNull;
    final mismatch =
        candidate != null && currency != null && candidate.currency != currency;
    final ok =
        actual.account == expected &&
        actual.strategy == strategy &&
        mismatch == (id == 'U4-10' || id == 'U4-13');
    if (ok) passed++;
    stdout.writeln(
      jsonEncode({
        'case': id,
        'text': text,
        'expected_account': expected,
        'actual_account': actual.account,
        'expected_strategy': strategy,
        'strategy': actual.strategy,
        'matches': actual.matches,
        'currency_mismatch': mismatch,
        'passed': ok,
      }),
    );
  }
  return passed;
}
