import 'package:budget_wise/shared/widgets/summary_card.dart' as shared;
import 'package:flutter/material.dart';

import 'package:budget_wise/l10n/l10n_extension.dart';

import 'statistics_format.dart';
import '../../../shared/constants/colors.dart';
import '../../../shared/constants/spacing.dart';

class SummaryCards extends StatelessWidget {
  final double totalIncome;
  final double totalExpenses;
  final double totalSavings;
  final double totalSubscriptions;
  final String currency;
  final VoidCallback onIncomeTap;
  final VoidCallback onExpenseTap;

  const SummaryCards({
    super.key,
    required this.totalIncome,
    required this.totalExpenses,
    required this.totalSavings,
    required this.totalSubscriptions,
    required this.currency,
    required this.onIncomeTap,
    required this.onExpenseTap,
  });

  @override
  Widget build(BuildContext context) {
    final formatter = statisticsMoney(context, currency);

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: shared.SummaryCard(
                isCompact: true,
                title: context.l10n.totalIncome,
                amount: formatter.format(totalIncome),
                amountColor: AppColors.income,
                onTap: onIncomeTap,
                hasFixedHeight: true,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: shared.SummaryCard(
                isCompact: true,
                title: context.l10n.totalExpenses,
                amount: formatter.format(totalExpenses),
                amountColor: AppColors.expense,
                onTap: onExpenseTap,
                hasFixedHeight: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: shared.SummaryCard(
                isCompact: true,
                title: context.savingsThisMonth,
                amount: formatter.format(totalSavings),
                amountColor: AppColors.savings,
                hasFixedHeight: true,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: shared.SummaryCard(
                isCompact: true,
                title: context.paidSubscriptions,
                amount: formatter.format(totalSubscriptions),
                amountColor: AppColors.subscription,
                hasFixedHeight: true,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
