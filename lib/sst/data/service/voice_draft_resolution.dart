import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/category/data/models/category_model.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';

import '../parser/voice_parser.dart';

bool _containsPhrase(String text, String phrase) {
  final normalized = normalizeVoiceText(phrase);
  return normalized.isNotEmpty && ' $text '.contains(' $normalized ');
}

List<AccountModel> voiceAccounts(List<AccountModel> accounts, String userId) =>
    accounts
        .where(
          (account) =>
              account.id.isNotEmpty &&
              (account.userId.isEmpty || account.userId == userId) &&
              account.accountType != AccountType.gold &&
              RegExp(r'^[A-Z]{3}$').hasMatch(account.currency),
        )
        .toList();

List<CategoryModel> voiceCategories(
  List<CategoryModel> categories,
  String userId,
  TransactionType type,
) => categories
    .where(
      (category) =>
          category.id.isNotEmpty &&
          (category.userId.isEmpty || category.userId == userId) &&
          category.type == type &&
          !category.isSystem &&
          !SystemCategoryIds.isSystem(category.id),
    )
    .toList();

AccountModel? suggestVoiceAccount(
  VoiceDraft draft,
  List<AccountModel> accounts,
) {
  final text = normalizeVoiceText(draft.description);
  final named = accounts
      .where(
        (account) => [
          account.title,
          if (account.cardBankName != null) account.cardBankName!,
          if (account.walletProvider != null) account.walletProvider!,
        ].any((name) => _containsPhrase(text, name)),
      )
      .toList();
  if (named.isNotEmpty) return named.length == 1 ? named.single : null;
  final types = <AccountType>{
    if (['كاش', 'نقدي', 'نقدا'].any((word) => _containsPhrase(text, word)))
      AccountType.cash,
    if ([
      'البنك',
      'الفيزا',
      'فيزا',
      'ميزة',
      'الكارت',
    ].any((word) => _containsPhrase(text, word)))
      AccountType.card,
    if ([
      'المحفظة',
      'فودافون كاش',
      'اتصالات كاش',
      'اورنج كاش',
    ].any((word) => _containsPhrase(text, word)))
      AccountType.wallet,
  };
  if (types.isNotEmpty) {
    if (types.contains(AccountType.wallet)) types.remove(AccountType.cash);
    final matches = accounts
        .where((account) => types.contains(account.accountType))
        .toList();
    return matches.length == 1 ? matches.single : null;
  }
  final eligible = accounts
      .where((a) => draft.currency == null || a.currency == draft.currency)
      .toList();
  final defaults = eligible.where((a) => a.isDefault).toList();
  return defaults.length == 1
      ? defaults.single
      : eligible.length == 1
      ? eligible.single
      : null;
}

CategoryModel? suggestVoiceCategory(
  VoiceDraft draft,
  List<CategoryModel> categories,
) {
  final text = normalizeVoiceText(draft.description);
  final named = categories
      .where((c) => _containsPhrase(text, c.categoryTitle))
      .toList();
  if (named.isNotEmpty) return named.length == 1 ? named.single : null;
  const aliases = {
    ['food', 'food & dining', 'أكل', 'طعام', 'مطاعم']: [
      'أكل',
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
  final matches = categories
      .where(
        (c) => aliases.entries.any(
          (entry) =>
              entry.key.any(
                (label) =>
                    normalizeVoiceText(c.categoryTitle) ==
                    normalizeVoiceText(label),
              ) &&
              entry.value.any((hint) => _containsPhrase(text, hint)),
        ),
      )
      .toList();
  return matches.length == 1 ? matches.single : null;
}
