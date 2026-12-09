import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:budget_wise/shared/widgets/transaction_list_view.dart';
import 'package:budget_wise/statistics/data/models/statistics_transactions.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_state.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

Future<void> showStatisticsTransactions(
  BuildContext context, {
  required DateTime month,
  required String currency,
  required TransactionType type,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DraggableScrollableSheet(
      shouldCloseOnMinExtent: false,
      initialChildSize: 0.85,
      minChildSize: 0.65,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Material(
          color: AppColors.primaryBackground,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
          clipBehavior: Clip.antiAlias,
          child: BlocBuilder<TransactionBloc, TransactionState>(
            builder: (context, state) {
              final entries = [
                for (final transaction in state.transactionsList)
                  if (transaction.type == type &&
                      transaction.transactionCurrency == currency &&
                      countsAsCashFlow(transaction) &&
                      isStatisticsAmount(transaction) &&
                      isInStatisticsMonth(transaction, month))
                    transaction,
              ]..sort((a, b) => b.transactionDate.compareTo(a.transactionDate));
              final label = type == TransactionType.income
                  ? context.l10n.income
                  : context.l10n.expenses;
              final monthLabel = DateFormat.yMMM(
                Localizations.localeOf(context).toString(),
              ).format(month);
              return CustomScrollView(
                controller: scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: BottomSheetService.header(
                      title: label,
                      isRoot: true,
                      hasPadding: true,
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(
                        '$monthLabel · $currency',
                        style: AppTextStyles.bodyMedium,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    sliver: TransactionListView.sliver(transactions: entries),
                  ),
                ],
              );
            },
          ),
        );
      },
    ),
  );
}
