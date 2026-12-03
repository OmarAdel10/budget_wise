import 'package:budget_wise/shared/widgets/currency_prefix.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/utils/thousands_formatter.dart';
import 'package:budget_wise/shared/widgets/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class BalanceInputWithCurrency extends StatelessWidget {
  final TextEditingController balanceController;
  final ValueNotifier<String?>? selectedCurrency;
  final ValueNotifier<String>? currencyTitleNotifier;
  final ValueNotifier<IconData>? currencyIconNotifier;
  final ValueNotifier<bool>? currencyIsSelectedNotifier;
  final Color? currencyIconBackgroundColor;
  final bool hasPadding;
  final bool hasDecoration;
  final bool hasCurrencyPrefix;
  final bool hasClearSuffix;
  final String? hint;
  final bool hasTitle;
  final Color backgroundColor;
  final String? fieldCustomTitle;
  final String? Function(String?)? validator;
  final bool isInitialBalanceField;
  final bool isLowBalanceField;
  final bool isReminderBalanceField;
  final bool isSavingBalanceField;
  final String? suffixText;
  final String? errorText;
  final bool isValid;
  final ValueChanged<String>? onChanged;
  final String? currencyErrorText;
  final VoidCallback? onCurrencyPickerClosed;

  const BalanceInputWithCurrency({
    super.key,
    required this.balanceController,
    this.selectedCurrency,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
    this.currencyIconBackgroundColor,
    this.errorText,
    this.onChanged,
    this.currencyErrorText,
    this.onCurrencyPickerClosed,
    this.isValid = true,
    this.hasPadding = true,
    this.hasDecoration = true,
    this.hasCurrencyPrefix = true,
    this.hasClearSuffix = false,
    this.hint,
    this.hasTitle = true,
    this.fieldCustomTitle,
    this.backgroundColor = AppColors.inputBackground,
    this.validator,
    this.suffixText,
  }) : isInitialBalanceField = false,
       isLowBalanceField = false,
       isReminderBalanceField = false,
       isSavingBalanceField = false;

  const BalanceInputWithCurrency.initialBalance({
    super.key,
    required this.balanceController,
    this.selectedCurrency,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
    this.currencyIconBackgroundColor,
    this.errorText,
    this.onChanged,
    this.currencyErrorText,
    this.onCurrencyPickerClosed,
    this.isValid = true,
    this.hasPadding = false,
    this.hasDecoration = false,
    this.hasClearSuffix = false,
    this.hint,
    this.hasTitle = true,
    this.backgroundColor = AppColors.cardBackground,
    this.fieldCustomTitle,
    this.validator,
  }) : hasCurrencyPrefix = true,
       isInitialBalanceField = true,
       isLowBalanceField = false,
       isReminderBalanceField = false,
       isSavingBalanceField = false,
       suffixText = '';

  const BalanceInputWithCurrency.lowBalance({
    super.key,
    required this.balanceController,
    this.selectedCurrency,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
    this.currencyIconBackgroundColor,
    this.errorText,
    this.onChanged,
    this.currencyErrorText,
    this.onCurrencyPickerClosed,
    this.isValid = true,
    this.hasPadding = true,
    this.hasDecoration = true,
    this.hasClearSuffix = false,
    this.hint,
    this.hasTitle = true,
    this.backgroundColor = AppColors.inputBackground,
    this.fieldCustomTitle,
    this.validator,
    this.suffixText,
  }) : hasCurrencyPrefix = false,
       isInitialBalanceField = false,
       isLowBalanceField = true,
       isReminderBalanceField = false,
       isSavingBalanceField = false;

  const BalanceInputWithCurrency.reminderBalance({
    super.key,
    required this.balanceController,
    this.selectedCurrency,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
    this.currencyIconBackgroundColor,
    this.errorText,
    this.onChanged,
    this.currencyErrorText,
    this.onCurrencyPickerClosed,
    this.isValid = true,
    this.hasPadding = true,
    this.hasDecoration = true,
    this.hasClearSuffix = false,
    this.hint,
    this.hasTitle = true,
    this.backgroundColor = AppColors.inputBackground,
    this.fieldCustomTitle,
    this.validator,
    this.suffixText,
  }) : hasCurrencyPrefix = false,
       isInitialBalanceField = false,
       isLowBalanceField = false,
       isReminderBalanceField = true,
       isSavingBalanceField = false;

  const BalanceInputWithCurrency.savingBalance({
    super.key,
    required this.balanceController,
    this.selectedCurrency,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
    this.currencyIconBackgroundColor,
    this.errorText,
    this.onChanged,
    this.currencyErrorText,
    this.onCurrencyPickerClosed,
    this.isValid = true,
    this.hasClearSuffix = false,
    this.hint,
    this.hasTitle = true,
    this.backgroundColor = AppColors.inputBackground,
    this.fieldCustomTitle,
    this.validator,
    this.suffixText,
    this.hasCurrencyPrefix = true,
  }) : hasDecoration = false,
       hasPadding = false,
       isInitialBalanceField = false,
       isLowBalanceField = false,
       isReminderBalanceField = false,
       isSavingBalanceField = true;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasTitle) ...[
          Text(
            fieldCustomTitle != null && fieldCustomTitle!.isNotEmpty
                ? fieldCustomTitle!
                : isSavingBalanceField
                ? context.l10n.targetAmount
                : isReminderBalanceField
                ? context.l10n.reminderBeforeDays
                : isInitialBalanceField
                ? isLowBalanceField
                      ? context.l10n.lowBalanceAlertAmount
                      : context.l10n.addAccountInitialBalanceLabel
                : context.l10n.currentBalance,
            style: isSavingBalanceField
                ? AppTextStyles.bodyMedium
                : AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
          ),
        ],
        const SizedBox(height: AppSpacing.sm + 1),
        CustomTextField(
          bgColor: backgroundColor,
          controller: balanceController,
          onChanged: onChanged,
          hintText: hint ?? context.l10n.addAccountInitialBalancePlaceholder,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9\.]')),
            ThousandsSeparatorInputFormatter(),
          ],
          prefixIcon: hasCurrencyPrefix
              ? CurrencyPrefix(
                  selectedCurrencyNotifier: selectedCurrency!,
                  currencyTitleNotifier: currencyTitleNotifier,
                  currencyIconNotifier: currencyIconNotifier,
                  currencyIsSelectedNotifier: currencyIsSelectedNotifier,
                  currencyIconBackgroundColor: currencyIconBackgroundColor,
                  usePageNavigation: true,
                  hasError: currencyErrorText != null,
                  onPickerClosed: onCurrencyPickerClosed,
                )
              : null,
          suffixIcon: hasClearSuffix
              ? IconButton(
                  onPressed: () => balanceController.clear(),
                  icon: Icon(
                    PhosphorIconsBold.x,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                )
              : null,
          suffixText: suffixText,
          validator: validator,
          errorText: errorText,
          isValid: isValid,
        ),
        if (currencyErrorText case final message?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger),
            ),
          ),
      ],
    );

    if (!hasDecoration) {
      return Padding(
        padding: hasPadding
            ? const EdgeInsets.all(AppSpacing.lg)
            : EdgeInsets.zero,
        child: content,
      );
    }

    return Container(
      padding: hasPadding ? const EdgeInsets.all(AppSpacing.lg) : null,
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      ),
      child: content,
    );
  }
}
