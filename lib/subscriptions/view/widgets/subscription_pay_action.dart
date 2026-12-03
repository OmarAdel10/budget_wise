import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/utils/app_toast.dart';
import 'package:budget_wise/subscriptions/data/models/subscription_model.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_view_model.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class SubscriptionPayAction extends StatefulWidget {
  final SubscriptionModel subscriptionModel;
  final ValueNotifier<bool> isOverdueNotifier;

  const SubscriptionPayAction({
    super.key,
    required this.subscriptionModel,
    required this.isOverdueNotifier,
  });

  @override
  State<SubscriptionPayAction> createState() => _SubscriptionPayActionState();
}

class _SubscriptionPayActionState extends State<SubscriptionPayAction> {
  bool _paying = false;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: widget.isOverdueNotifier,
      builder: (context, isOverdue, child) {
        if (!isOverdue || widget.subscriptionModel.inActive) {
          return const SizedBox.shrink();
        } else {
          final subscription = widget.subscriptionModel;
          final account = context.select<AccountBloc, ({String currency})?>((
            bloc,
          ) {
            final account = bloc.state.accountsList
                .where((item) => item.id == subscription.accountId)
                .firstOrNull;
            return account == null ? null : (currency: account.currency);
          });
          final canPay = account?.currency == subscription.currency;

          return Column(
            children: [
              if (!canPay) ...[
                Text(
                  account == null
                      ? context.l10n.selectAccountLabel
                      : context.l10n.voiceCurrencyMismatch,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.danger,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              RepaintBoundary(
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _paying || !canPay
                        ? null
                        : () async {
                            setState(() => _paying = true);
                            try {
                              await context
                                  .read<SubscriptionBloc>()
                                  .payDueOccurrence(
                                    subscriptionId: subscription.id,
                                    expectedDueDate:
                                        subscription.nextBillingDate,
                                    l10n: context.l10n,
                                    onBudgetExceeded: () {
                                      if (!mounted) return;
                                      AppToast.show(
                                        this.context,
                                        title: this
                                            .context
                                            .l10n
                                            .budgetLimitExceeded,
                                        type: AppToastType.warning,
                                      );
                                    },
                                  );
                            } catch (_) {
                              if (mounted) {
                                AppToast.show(
                                  this.context,
                                  title: this.context.l10n.operationFailed,
                                  type: AppToastType.error,
                                );
                              }
                              return;
                            } finally {
                              if (mounted) setState(() => _paying = false);
                            }
                            if (!context.mounted) return;

                            showModalBottomSheet(
                              context: context,
                              backgroundColor: Colors.transparent,
                              useSafeArea: true,
                              builder: (context) => Container(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                decoration: const BoxDecoration(
                                  color: AppColors.secondaryBackground,
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.circular(
                                      AppSpacing.radiusLg,
                                    ),
                                    topRight: Radius.circular(
                                      AppSpacing.radiusLg,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      PhosphorIconsFill.checkCircle,
                                      color: AppColors.success,
                                      size: 80,
                                    ),
                                    const SizedBox(height: AppSpacing.md),
                                    Text(
                                      context.l10n.markedAsPaid,
                                      style: AppTextStyles.heading3,
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: AppSpacing.lg),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton(
                                        onPressed: () {
                                          Navigator.pop(context); // Close sheet
                                          Navigator.pop(
                                            context,
                                          ); // Close detail screen
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              AppColors.primaryAccent,
                                          foregroundColor:
                                              AppColors.textInverse,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: AppSpacing.md,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              AppSpacing.radiusMd,
                                            ),
                                          ),
                                        ),
                                        child: Text(context.l10n.continueWord),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryAccent,
                      foregroundColor: AppColors.textInverse,
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                      ),
                    ),
                    child: _paying
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(context.l10n.payToRenew),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          );
        }
      },
    );
  }
}
