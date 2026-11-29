import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view/widgets/account_type_tile.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';

import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class AccountTypeSelection extends StatelessWidget {
  const AccountTypeSelection({
    super.key,
    required this.selectedAccount,
    required this.onAccountTypeSelected,
  });

  final ValueNotifier<AccountType> selectedAccount;
  final ValueChanged<AccountType> onAccountTypeSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.addAccountTypeHeader,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ValueListenableBuilder<AccountType>(
          valueListenable: selectedAccount,
          builder: (context, type, _) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _TypeTab(
                        label: context.l10n.addAccountTypeCash,
                        icon: PhosphorIconsRegular.currencyCircleDollar,
                        selected: type == AccountType.cash,
                        accentColor: AppColors.primaryAccent,
                        onTap: () => onAccountTypeSelected(AccountType.cash),
                      ),
                    ),
                    Expanded(
                      child: _TypeTab(
                        label: context.l10n.addAccountTypeCard,
                        icon: PhosphorIconsRegular.creditCard,
                        selected: type == AccountType.card,
                        accentColor: AppColors.subscription,
                        onTap: () => onAccountTypeSelected(AccountType.card),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _TypeTab(
                        label: context.l10n.addAccountTypeWallet,
                        icon: PhosphorIconsRegular.deviceMobile,
                        selected: type == AccountType.wallet,
                        accentColor: AppColors.categoryPink,
                        onTap: () => onAccountTypeSelected(AccountType.wallet),
                      ),
                    ),
                    Expanded(
                      child: _TypeTab(
                        label: context.l10n.addAccountTypeBank,
                        icon: PhosphorIconsRegular.bank,
                        selected: type == AccountType.bank,
                        accentColor: AppColors.transfer,
                        onTap: () => onAccountTypeSelected(AccountType.bank),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _TypeTab(
                        label: context.l10n.addAccountTypeGold,
                        icon: PhosphorIconsRegular.coin,
                        selected: type == AccountType.gold,
                        accentColor: AppColors.categoryYellow,
                        onTap: () => onAccountTypeSelected(AccountType.gold),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _TypeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;

  const _TypeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: 0.06)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: selected ? accentColor : AppColors.borderColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? accentColor : AppColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text(
              label,
              style: AppTextStyles.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? accentColor : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
