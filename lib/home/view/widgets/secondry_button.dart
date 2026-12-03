import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/utils/app_box_shadow.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class SecondryButton extends StatelessWidget {
  const SecondryButton({super.key, required this.isVoice, required this.onTap});

  final bool isVoice;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.cardBackground.withValues(alpha: 0.2),
          border: Border.all(color: AppColors.borderColor, width: 1.5),
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          boxShadow: [AppBoxShadow()],
        ),
        child: Row(
          children: [
            Text(
              isVoice
                  ? context.l10n.voiceNote
                  : context.l10n.addTransactionTitle,
              style: AppTextStyles.bodySmall,
            ),
            const SizedBox(width: AppSpacing.sm - 2),
            Icon(
              isVoice
                  ? PhosphorIconsBold.microphone
                  : PhosphorIconsBold.plusCircle,
              size: 11,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
