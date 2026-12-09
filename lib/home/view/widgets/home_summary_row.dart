import 'package:budget_wise/transaction/view/widgets/all_transactions_bottom_sheet.dart';
import 'package:budget_wise/home/view/widgets/home_balance_format.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/widgets/summary_card.dart';
import 'package:flutter/material.dart';

class HomeSummaryRow extends StatelessWidget {
  final double totalIncome;
  final double totalExpenses;
  final String? currencyCode;
  final bool isCollapsed;

  const HomeSummaryRow({
    super.key,
    required this.totalIncome,
    required this.totalExpenses,
    required this.currencyCode,
    required this.isCollapsed,
  });

  @override
  Widget build(BuildContext context) {
    final currency = currencyCode;
    final money = currency == null ? null : homeMoney(context, currency);
    return Row(
      children: [
        Expanded(
          child: SummaryCard(
            title: context.l10n.income,
            amount: money?.format(totalIncome) ?? '—',
            amountColor: AppColors.income,
            onTap: () {
              AllTransactionsBottomSheet.show(context, initialTab: 'income');
            },
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: SummaryCard(
            title: context.l10n.spent,
            amount: money?.format(totalExpenses) ?? '—',
            amountColor: AppColors.expense,
            onTap: () {
              AllTransactionsBottomSheet.show(context, initialTab: 'expense');
            },
          ),
        ),
      ],
    );
  }
}
