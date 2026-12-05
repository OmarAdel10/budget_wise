// Standalone voice category/account matching evaluation.
// Run with: dart tool/voice_match_evaluation.dart
import 'dart:convert';
import 'dart:io';

import 'package:budget_wise/sst/data/service/voice_account_match.dart';
import 'package:budget_wise/sst/data/service/voice_category_match.dart';

typedef CategoryFixture = ({String category, String title});
typedef AccountFixture = ({
  String account,
  String title,
  String kind,
  String currency,
  bool isDefault,
  String? bank,
  String? walletProvider,
});

const salary = (category: 'salary', title: 'Salary');
const fuel = (category: 'fuel', title: 'Fuel');
const transportation = (category: 'transportation', title: 'Transportation');
const food = (category: 'food', title: 'Food');
const coffee = (category: 'coffee', title: 'Coffee');
const coffey = (category: 'coffey', title: 'Coffey');

AccountFixture account({
  required String id,
  required String title,
  String kind = 'cash',
  String currency = 'EGP',
  bool isDefault = false,
  String? bank,
  String? walletProvider,
}) => (
  account: id,
  title: title,
  kind: kind,
  currency: currency,
  isDefault: isDefault,
  bank: bank,
  walletProvider: walletProvider,
);

final travelExact = account(
  id: 'travel_exact',
  title: 'Travel Wallet',
  kind: 'wallet',
);
final travelFuzzy = account(
  id: 'travel_fuzzy',
  title: 'Travel Wallett',
  kind: 'wallet',
);
final ahli = account(
  id: 'ahli',
  title: 'My Account',
  kind: 'card',
  bank: 'البنك الأهلي',
);
final misr = account(
  id: 'misr',
  title: 'Other Account',
  kind: 'card',
  bank: 'بنك مصر',
);
final ahliOne = account(
  id: 'ahli_one',
  title: 'Account One',
  kind: 'card',
  bank: 'البنك الأهلي',
);
final ahliTwo = account(
  id: 'ahli_two',
  title: 'Account Two',
  kind: 'card',
  bank: 'بنك الأهلي',
);
final ahliEgp = account(
  id: 'ahli_egp',
  title: 'EGP Account',
  kind: 'card',
  currency: 'EGP',
  bank: 'البنك الأهلي',
);
final ahliUsd = account(
  id: 'ahli_usd',
  title: 'USD Account',
  kind: 'card',
  currency: 'USD',
  bank: 'البنك الأهلي',
);
final ahliCard = account(
  id: 'ahli_card',
  title: 'My Card',
  kind: 'card',
  bank: 'البنك الأهلي',
);
final travelArabic = account(
  id: 'travel_arabic',
  title: 'محفظة السفر',
  kind: 'wallet',
);
final vodafone = account(
  id: 'vodafone',
  title: 'Vodafone Cash',
  kind: 'wallet',
  walletProvider: 'Vodafone Cash',
);
final defaultAccount = account(
  id: 'default',
  title: 'Default Account',
  isDefault: true,
);
final otherAccount = account(id: 'other', title: 'Other Account');
final usdCash = account(
  id: 'usd_cash',
  title: 'USD Cash',
  kind: 'cash',
  currency: 'USD',
);
final usdCard = account(
  id: 'usd_card',
  title: 'USD Card',
  kind: 'card',
  currency: 'USD',
);

void main() {
  final categoryResults = <Map<String, Object?>>[];
  final accountResults = <Map<String, Object?>>[];

  void categoryCase({
    required String name,
    required String description,
    String? source,
    required List<CategoryFixture> candidates,
    required String? expected,
    required String strategy,
    Map<String, String>? learnedPhrases,
  }) {
    final result = matchVoiceCategory(
      description: description,
      source: source,
      candidates: candidates,
      learnedPhrases: learnedPhrases,
      categoryById: learnedPhrases != null
          ? (id) =>
                candidates.where((c) => c.category == id).firstOrNull?.category
          : null,
    );
    final passed = result.category == expected && result.strategy == strategy;
    categoryResults.add({
      'name': name,
      'description': description,
      'source': source,
      'expected': expected,
      'expectedStrategy': strategy,
      'actual': result.category,
      'actualStrategy': result.strategy,
      'matches': result.matches,
      'passed': passed,
    });
  }

  void accountCase({
    required String name,
    required String text,
    required List<AccountFixture> candidates,
    required String? expected,
    required String strategy,
    String? currency = 'EGP',
    bool hasDetachedCashCue = false,
  }) {
    final result = matchVoiceAccount(
      text: text,
      currency: currency,
      candidates: candidates,
      hasDetachedCashCue: hasDetachedCashCue,
    );
    final passed = result.account == expected && result.strategy == strategy;
    accountResults.add({
      'name': name,
      'text': text,
      'currency': currency,
      'hasDetachedCashCue': hasDetachedCashCue,
      'expected': expected,
      'expectedStrategy': strategy,
      'actual': result.account,
      'actualStrategy': result.strategy,
      'matches': result.matches,
      'passed': passed,
    });
  }

  // Category: salary aliases for observed income phrases.
  categoryCase(
    name: 'salary from أبطت',
    description: 'أبطت خمس تلاف جنيه',
    candidates: const [salary, fuel, transportation],
    expected: 'salary',
    strategy: 'category_alias',
  );
  // The parser strips the leading income cue from the description, so the
  // resolver must fall back to the source for alias evidence only.
  categoryCase(
    name: 'salary from أبطت with empty parser description',
    description: '',
    source: 'أبطت خمس تلاف جنيه',
    candidates: const [salary, fuel, transportation],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'non-empty description still controls matching',
    description: 'بنزين',
    source: 'أبطت خمس تلاف جنيه',
    candidates: const [salary, fuel],
    expected: 'fuel',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from اخدت مرتب',
    description: 'اخدت مرتب',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from اخدت المرتب',
    description: 'اخدت المرتب',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from اخذت مرتب',
    description: 'اخذت مرتب',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from اخذت المرتب',
    description: 'اخذت المرتب',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from اخت المرتب',
    description: 'اخت المرتب',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary with amount',
    description: 'اخدت المرتب خمس تلاف جنيه',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from أبط with amount',
    description: 'أبط خمس تلاف جنية',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from قبضت',
    description: 'قبضت خمس تلاف جنيه',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'salary from قبضنا',
    description: 'قبضنا خمس تلاف',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );

  // Category: bare ابط is a weak salary cue only when no other token exists.
  categoryCase(
    name: 'bare ابط matches salary',
    description: 'ابط الف',
    candidates: const [salary, fuel],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'ابط with amount matches salary',
    description: 'ابط خمسين',
    candidates: const [salary, food],
    expected: 'salary',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'ابط in unrelated context does not match',
    description: 'ابط الكورة',
    candidates: const [salary, food],
    expected: null,
    strategy: 'no_category_match',
  );
  categoryCase(
    name: 'bare ابط with empty parser description matches salary',
    description: '',
    source: 'ابط الف',
    candidates: const [salary, fuel],
    expected: 'salary',
    strategy: 'category_alias',
  );

  // Category: fuel is not transportation.
  categoryCase(
    name: 'بنزين maps to fuel',
    description: 'صرفت متين بنزين',
    candidates: const [fuel, transportation],
    expected: 'fuel',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'البنزين maps to fuel',
    description: 'صرفت متين البنزين',
    candidates: const [fuel, transportation],
    expected: 'fuel',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'بنزين never maps to transportation',
    description: 'صرفت متين بنزين',
    candidates: const [transportation],
    expected: null,
    strategy: 'no_category_match',
  );

  // Category: exact names outrank fuzzy candidates.
  categoryCase(
    name: 'exact category outranks fuzzy',
    description: 'Coffee',
    candidates: const [coffee, coffey],
    expected: 'coffee',
    strategy: 'exact_category_phrase',
  );
  categoryCase(
    name: 'similar category names stay ambiguous',
    description: 'Coffe',
    candidates: const [coffee, coffey],
    expected: null,
    strategy: 'ambiguous_fuzzy_category',
  );
  categoryCase(
    name: 'no eligible category',
    description: 'مرتب',
    candidates: const [],
    expected: null,
    strategy: 'no_category_match',
  );
  categoryCase(
    name: 'salary aliases can be ambiguous',
    description: 'مرتب',
    candidates: const [salary, (category: 'salary_ar', title: 'المرتب')],
    expected: null,
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'category title is preserved for display',
    description: 'أكل',
    candidates: const [(category: 'food_ar', title: 'الأكل')],
    expected: 'food_ar',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'ineligible salary category is not suggested',
    description: 'مرتب',
    candidates: const [fuel, transportation],
    expected: null,
    strategy: 'no_category_match',
  );
  categoryCase(
    name: 'exact Arabic salary title wins',
    description: 'مرتب',
    candidates: const [(category: 'salary_ar', title: 'مرتب')],
    expected: 'salary_ar',
    strategy: 'exact_category_phrase',
  );
  // Exact match: description equals category title.
  categoryCase(
    name: 'exact category title transportation',
    description: 'مواصلات',
    candidates: const [
      (category: 'transportation', title: 'مواصلات'),
      (category: 'fuel', title: 'وقود'),
    ],
    expected: 'transportation',
    strategy: 'exact_category_phrase',
  );
  // Exact match: title contains description (bidirectional).
  categoryCase(
    name: 'exact category title contains description',
    description: 'مواصلات',
    candidates: const [
      (category: 'transportation_general', title: 'مواصلات عامة'),
      (category: 'fuel', title: 'وقود'),
    ],
    expected: 'transportation_general',
    strategy: 'exact_category_phrase',
  );
  // Exact match: description contains title (bidirectional).
  categoryCase(
    name: 'exact description contains category title',
    description: 'مواصلات عامة',
    candidates: const [
      (category: 'transportation', title: 'مواصلات'),
      (category: 'fuel', title: 'وقود'),
    ],
    expected: 'transportation',
    strategy: 'exact_category_phrase',
  );
  // Expanded keyword aliases: food keywords.
  categoryCase(
    name: 'food keyword فول',
    description: 'فول',
    candidates: const [
      (category: 'food', title: 'food'),
      (category: 'fuel', title: 'fuel'),
    ],
    expected: 'food',
    strategy: 'category_alias',
  );
  categoryCase(
    name: 'food keyword فول وطعمية',
    description: 'فول وطعمية',
    candidates: const [
      (category: 'food', title: 'food'),
      (category: 'fuel', title: 'fuel'),
    ],
    expected: 'food',
    strategy: 'category_alias',
  );
  // User-learned phrases: exact match.
  categoryCase(
    name: 'learned phrase exact match',
    description: 'فول وطعمية',
    candidates: const [
      (category: 'food', title: 'food'),
      (category: 'fuel', title: 'fuel'),
    ],
    expected: 'food',
    strategy: 'category_alias',
    learnedPhrases: {'فول وطعمية': 'food'},
  );
  // User-learned phrases: single word match.
  categoryCase(
    name: 'learned phrase single word',
    description: 'فول',
    candidates: const [
      (category: 'food', title: 'food'),
      (category: 'fuel', title: 'fuel'),
    ],
    expected: 'food',
    strategy: 'category_alias',
    learnedPhrases: {'فول': 'food'},
  );
  // User-learned phrases: fuzzy match with confidence.
  categoryCase(
    name: 'learned phrase fuzzy match',
    description: 'فول وطعميه', // slight typo: طعميه vs طعمية
    candidates: const [
      (category: 'food', title: 'food'),
      (category: 'fuel', title: 'fuel'),
    ],
    expected: 'food',
    strategy: 'category_alias',
    learnedPhrases: {'فول وطعمية': 'food'},
  );

  // Account: exact account names outrank fuzzy candidates.
  accountCase(
    name: 'exact account outranks fuzzy',
    text: 'دفعت من محفظة Travel Wallet',
    candidates: [travelExact, travelFuzzy],
    expected: 'travel_exact',
    strategy: 'exact_account_phrase',
  );
  accountCase(
    name: 'exact Arabic account name',
    text: 'دفعت من محفظة السفر',
    candidates: [travelArabic],
    expected: 'travel_arabic',
    strategy: 'exact_account_phrase',
  );

  // Account: conservative fuzzy fallback.
  accountCase(
    name: 'fuzzy account typo',
    text: 'دفعت من حساب البنك الاهل',
    candidates: [ahli, misr],
    expected: 'ahli',
    strategy: 'fuzzy_account_phrase',
  );
  accountCase(
    name: 'similar account names stay ambiguous',
    text: 'دفعت من حساب البنك الاهل',
    candidates: [ahliOne, ahliTwo],
    expected: null,
    strategy: 'ambiguous_fuzzy_account',
  );

  // Account: currency compatibility.
  accountCase(
    name: 'fuzzy account respects EGP',
    text: 'دفعت من حساب البنك الاهل',
    currency: 'EGP',
    candidates: [ahliEgp, ahliUsd],
    expected: 'ahli_egp',
    strategy: 'fuzzy_account_phrase',
  );
  accountCase(
    name: 'fuzzy account respects USD',
    text: 'دفعت من حساب البنك الاهل',
    currency: 'USD',
    candidates: [ahliEgp, ahliUsd],
    expected: 'ahli_usd',
    strategy: 'fuzzy_account_phrase',
  );
  accountCase(
    name: 'fuzzy account rejects incompatible currency',
    text: 'دفعت من حساب البنك الاهل',
    currency: 'EUR',
    candidates: [ahliEgp, ahliUsd],
    expected: null,
    strategy: 'explicit_account_unresolved',
  );

  // Account: ownership/eligibility and provider safeguards.
  accountCase(
    name: 'no eligible account',
    text: 'دفعت من حساب البنك الاهلي',
    candidates: const [],
    expected: null,
    strategy: 'explicit_account_unresolved',
  );
  accountCase(
    name: 'explicit wallet provider',
    text: 'دفعت من فودافون كاش',
    candidates: [vodafone],
    expected: 'vodafone',
    strategy: 'explicit_wallet_provider',
  );
  accountCase(
    name: 'detached cash conflicts with exact card',
    text: 'دفعت من البنك الاهلي كاش',
    candidates: [ahliCard],
    hasDetachedCashCue: true,
    expected: null,
    strategy: 'conflicting_funding_cues',
  );
  accountCase(
    name: 'detached cash conflicts with fuzzy card',
    text: 'دفعت من البنك الاهل كاش',
    candidates: [ahliCard],
    hasDetachedCashCue: true,
    expected: null,
    strategy: 'conflicting_funding_cues',
  );
  accountCase(
    name: 'default account fallback preserved',
    text: 'دفعت',
    candidates: [defaultAccount, otherAccount],
    expected: 'default',
    strategy: 'default_account',
  );
  // Spoken currency with no default account: a single eligible account of that
  // currency is chosen.
  accountCase(
    name: 'spoken currency picks single eligible account',
    text: 'دفعت',
    currency: 'USD',
    candidates: [usdCard],
    expected: 'usd_card',
    strategy: 'only_currency_eligible_account',
  );
  // Spoken currency with multiple eligible accounts and a unique cash account:
  // the cash account wins.
  accountCase(
    name: 'spoken currency prefers the single cash account',
    text: 'دفعت',
    currency: 'USD',
    candidates: [usdCash, usdCard],
    expected: 'usd_cash',
    strategy: 'only_currency_eligible_account',
  );
  // Spoken currency with multiple eligible accounts and no unique cash account:
  // ambiguous.
  accountCase(
    name: 'spoken currency ambiguous without unique cash',
    text: 'دفعت',
    currency: 'USD',
    candidates: [
      usdCard,
      account(
        id: 'usd_card2',
        title: 'USD Card 2',
        kind: 'card',
        currency: 'USD',
      ),
    ],
    expected: null,
    strategy: 'ambiguous_currency_account',
  );

  final results = [...categoryResults, ...accountResults];
  final passed = results.where((result) => result['passed'] == true).length;
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert({
      'passed': passed,
      'total': results.length,
      'categories': categoryResults,
      'accounts': accountResults,
    }),
  );
  if (passed != results.length) exitCode = 1;
}
