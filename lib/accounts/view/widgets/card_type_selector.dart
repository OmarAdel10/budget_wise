import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/accounts/view/widgets/account_type_tile.dart';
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
        Text(
          context.l10n.addAccountCardTypeHeader,
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        ValueListenableBuilder<String>(
          valueListenable: selectedCardType,
          builder: (context, type, _) {
            return SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.14,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: AccountTypeTile(
                      label: context.l10n.addAccountCardTypeCredit,
                      icon: PhosphorIconsRegular.creditCard,
                      selected: type == 'credit',
                      accentColor: AppColors.subscription,
                      onTap: () => onCardTypeSelected('credit'),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AccountTypeTile(
                      label: context.l10n.addAccountCardTypePrepaid,
                      icon: PhosphorIconsRegular.identificationCard,
                      selected: type == 'prepaid',
                      accentColor: AppColors.subscription,
                      onTap: () => onCardTypeSelected('prepaid'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
