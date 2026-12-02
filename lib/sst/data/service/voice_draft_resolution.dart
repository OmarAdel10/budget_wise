import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/category/data/models/category_model.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';

import '../diagnostics/voice_diagnostics.dart';
import '../parser/voice_parser.dart';
import 'voice_account_match.dart';

bool _containsPhrase(String text, String phrase) {
  final normalized = normalizeVoiceText(phrase);
  return normalized.isNotEmpty && ' $text '.contains(' $normalized ');
}

List<AccountModel> voiceAccounts(List<AccountModel> accounts, String userId) =>
    accounts
        .where(
          (account) =>
              account.id.isNotEmpty &&
              account.userId == userId &&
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
  List<AccountModel> accounts, {
  VoiceTrace? trace,
  String? operation,
}) {
  final started = trace?.elapsedMs;
  AccountModel? report(String strategy, int matches, AccountModel? result) {
    trace?.event(
      'Resolver',
      'account.resolved',
      operation: operation,
      fields: () => {
        'strategy': strategy,
        'eligible': accounts.length,
        'matches': matches,
        'outcome': result != null
            ? 'selected'
            : matches > 1
            ? 'ambiguous'
            : 'unresolved',
        'currency_mismatch':
            result != null &&
            draft.currency != null &&
            draft.currency != result.currency,
        if (started != null) 'duration_ms': trace.elapsedMs! - started,
        if (VoiceDiagnostics.finances &&
            VoiceDiagnostics.permitsSpeech(draft.source)) ...{
          if (VoiceDiagnostics.transcripts)
            'reference': VoiceDiagnostics.safeSpeech(draft.description),
          'selected_type': result?.accountType.name,
          'selected_label': result == null
              ? null
              : VoiceDiagnostics.safeSpeech(result.title),
        },
      },
    );
    return result;
  }

  final match = matchVoiceAccount(
    text: draft.source,
    currency: draft.currency,
    candidates: [
      for (final account in accounts)
        (
          account: account,
          title: account.title,
          kind: account.accountType.name,
          currency: account.currency,
          isDefault: account.isDefault,
          bank: account.cardBankName,
          walletProvider: account.walletProvider,
        ),
    ],
  );
  return report(match.strategy, match.matches, match.account);
}

CategoryModel? suggestVoiceCategory(
  VoiceDraft draft,
  List<CategoryModel> categories, {
  VoiceTrace? trace,
  String? operation,
}) {
  final started = trace?.elapsedMs;
  CategoryModel? report(String strategy, int matches, CategoryModel? result) {
    trace?.event(
      'Resolver',
      'category.resolved',
      operation: operation,
      fields: () => {
        'strategy': strategy,
        'eligible_compatible': categories.length,
        'matches': matches,
        'outcome': result != null
            ? 'selected'
            : matches > 1
            ? 'ambiguous'
            : 'unresolved',
        'system_categories_excluded': true,
        'merchant_learning_used': false,
        if (started != null) 'duration_ms': trace.elapsedMs! - started,
        if (VoiceDiagnostics.finances &&
            VoiceDiagnostics.permitsSpeech(draft.source)) ...{
          if (VoiceDiagnostics.transcripts)
            'reference': VoiceDiagnostics.safeSpeech(draft.description),
          'selected_label': result == null
              ? null
              : VoiceDiagnostics.safeSpeech(result.categoryTitle),
        },
      },
    );
    return result;
  }

  final text = normalizeVoiceText(draft.description);
  final named = categories
      .where((c) => _containsPhrase(text, c.categoryTitle))
      .toList();
  if (named.isNotEmpty) {
    return report(
      'exact_category_phrase',
      named.length,
      named.length == 1 ? named.single : null,
    );
  }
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
  return report(
    'category_alias',
    matches.length,
    matches.length == 1 ? matches.single : null,
  );
}
