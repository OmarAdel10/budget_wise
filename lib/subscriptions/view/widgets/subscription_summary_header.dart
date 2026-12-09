import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/widgets/summary_card.dart';
import 'package:budget_wise/subscriptions/data/models/subscription_model.dart';
import 'package:budget_wise/subscriptions/data/utils/billing_utils.dart';
import 'package:budget_wise/subscriptions/utils/subscription_formatter.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class SubscriptionSummaryHeader extends StatelessWidget {
  const SubscriptionSummaryHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final subscriptions = context
        .select<SubscriptionBloc, List<SubscriptionModel>>(
          (bloc) => bloc.state.subscriptions,
        );
    final active = subscriptions.where((item) => !item.inActive);
    final activeCount = active.length;
    final inActiveCount = subscriptions.length - activeCount;
    final overdueCount = active
        .where((item) => BillingUtils.isOverdue(item.nextBillingDate))
        .length;
    final totals = <String, double>{};
    for (final item in active) {
      totals.update(
        item.currency,
        (current) =>
            current +
            BillingUtils.monthlyEquivalent(item.amount, item.billingCycle),
        ifAbsent: () =>
            BillingUtils.monthlyEquivalent(item.amount, item.billingCycle),
      );
    }
    final currencies = totals.keys.toList()..sort();

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: SummaryCard.subscriptions(
                title: context.l10n.totalMonthlySpend,
                amount: currencies.isEmpty
                    ? '0'
                    : SubscriptionFormatter.formatCurrency(
                        totals[currencies.first]!,
                        currencies.first,
                      ),
                amountColor: AppColors.primaryAccent,
                thirdWidget: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final currency in currencies.skip(1))
                      Text(
                        SubscriptionFormatter.formatCurrency(
                          totals[currency]!,
                          currency,
                        ),
                        style: AppTextStyles.heading3.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    if (currencies.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(context.l10n.yearly, style: AppTextStyles.bodySmall),
                      for (final currency in currencies)
                        Text(
                          SubscriptionFormatter.formatCurrency(
                            totals[currency]! * 12,
                            currency,
                          ),
                          style: AppTextStyles.bodyMedium,
                        ),
                    ],
                    const Divider(color: AppColors.borderColor),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            Text(
                              activeCount.toString(),
                              style: AppTextStyles.heading2.copyWith(
                                color: AppColors.primaryAccent,
                              ),
                            ),
                            Text(
                              context.l10n.active,
                              style: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.primaryAccent,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(
                          height: 45,
                          child: const VerticalDivider(
                            color: AppColors.borderColor,
                          ),
                        ),
                        Column(
                          children: [
                            Text(
                              inActiveCount.toString(),
                              style: AppTextStyles.heading2.copyWith(
                                color: Colors.orange,
                              ),
                            ),
                            Text(
                              context.l10n.inActive,
                              style: AppTextStyles.bodyLarge.copyWith(
                                color: Colors.orange,
                              ),
                            ),
                          ],
                        ),
                        SizedBox(
                          height: 45,
                          child: const VerticalDivider(
                            color: AppColors.borderColor,
                          ),
                        ),
                        Column(
                          children: [
                            Text(
                              overdueCount.toString(),
                              style: AppTextStyles.heading2.copyWith(
                                color: AppColors.danger,
                              ),
                            ),
                            Text(
                              context.l10n.overdue,
                              style: AppTextStyles.bodyLarge.copyWith(
                                color: AppColors.danger,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
