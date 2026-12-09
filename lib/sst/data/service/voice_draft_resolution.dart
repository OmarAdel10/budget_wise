import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/category/data/models/category_model.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';

import '../diagnostics/voice_diagnostics.dart';
import '../parser/voice_parser.dart';
import 'voice_account_match.dart';
import 'voice_category_match.dart';
import 'voice_learning_service.dart';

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
    hasDetachedCashCue: draft.detachedCashCue != null,
    detachedCashUncertain: draft.detachedCashUncertain,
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

({CategoryModel? category, String? matchedPhrase}) suggestVoiceCategory(
  VoiceDraft draft,
  List<CategoryModel> categories, {
  VoiceTrace? trace,
  String? operation,
}) {
  final started = trace?.elapsedMs;
  ({CategoryModel? category, String? matchedPhrase}) report(
    String strategy,
    int matches,
    CategoryModel? result,
    String? matchedPhrase,
  ) {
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
    return (category: result, matchedPhrase: matchedPhrase);
  }

  // Initialize the voice learning service (fire-and-forget; subsequent calls
  // will see the loaded map once init completes).
  VoiceLearningService().init();

  final match = matchVoiceCategory(
    description: draft.description,
    source: draft.source,
    candidates: [
      for (final category in categories)
        (category: category, title: category.categoryTitle),
    ],
    learnedPhrases: VoiceLearningService().learned,
    categoryById: (id) => categories.where((c) => c.id == id).firstOrNull,
  );
  return report(
    match.strategy,
    match.matches,
    match.category,
    match.matchedPhrase,
  );
}
