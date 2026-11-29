import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class CardTypeSelector extends StatelessWidget {
  const CardTypeSelector({
    super.key,
    required this.selectedCardType,
    required this.onCardTypeSelected,
  });

  final ValueNotifier<String> selectedCardType;
  final ValueChanged<String> onCardTypeSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.xs),
          child: Text(
            context.l10n.addAccountCardTypeHeader,
            style: AppTextStyles.bodyMedium.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
          ),
        ),
        ValueListenableBuilder<String>(
          valueListenable: selectedCardType,
          builder: (context, type, _) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _CardTypeTab(
                        label: context.l10n.addAccountCardTypeCredit,
                        icon: PhosphorIconsRegular.creditCard,
                        selected: type == 'credit',
                        accentColor: AppColors.subscription,
                        onTap: () => onCardTypeSelected('credit'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _CardTypeTab(
                        label: context.l10n.addAccountCardTypeDebit,
                        icon: PhosphorIconsRegular.creditCard,
                        selected: type == 'debit',
                        accentColor: AppColors.subscription,
                        onTap: () => onCardTypeSelected('debit'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _CardTypeTab(
                        label: context.l10n.addAccountCardTypePrepaid,
                        icon: PhosphorIconsRegular.identificationCard,
                        selected: type == 'prepaid',
                        accentColor: AppColors.subscription,
                        onTap: () => onCardTypeSelected('prepaid'),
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

class _CardTypeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final Color accentColor;

  const _CardTypeTab({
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
