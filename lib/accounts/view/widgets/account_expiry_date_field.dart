import 'package:budget_wise/accounts/data/models/card_formatters.dart';
import 'package:budget_wise/accounts/view/widgets/validation_icon.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';

import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/widgets/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AccountExpiryDateField extends StatelessWidget {
  const AccountExpiryDateField({
    super.key,
    required this.expiryController,
    this.isExpiryValid,
    this.onValidateExpiryDate,
    this.onChanged,
    this.errorText,
    this.isValid = true,
    this.hasPadding = true,
  });

  final TextEditingController expiryController;
  final ValueNotifier<bool>? isExpiryValid;
  final ValueChanged<String>? onValidateExpiryDate;
  final ValueChanged<String>? onChanged;
  final String? errorText;
  final bool isValid;
  final bool hasPadding;

  @override
  Widget build(BuildContext context) {
    final expiryValidity = isExpiryValid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.sm),
        CustomTextField(
          bgColor: AppColors.inputBackground,
          controller: expiryController,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
            CardExpirationFormatter(),
          ],
          errorText: errorText,
          isValid: isValid,
          suffixIcon: expiryValidity == null
              ? null
              : ValueListenableBuilder<bool>(
                  valueListenable: expiryValidity,
                  builder: (context, expiryValid, child) {
                    return ValidationIcon(
                      isValid: expiryValid,
                      text: expiryController.text,
                    );
                  },
                ),
          hintText: 'MM/YY',
          keyboardType: TextInputType.number,
          onChanged: onChanged ?? onValidateExpiryDate,
          validator: expiryValidity == null
              ? null
              : (value) {
                  if (value == null || value.isEmpty) {
                    return context.l10n.expiryDateCantLeftEmpty;
                  }
                  if (!expiryValidity.value) {
                    return context.l10n.youShouldEnterAValidExpiryDate;
                  }
                  return null;
                },
        ),
      ],
    );
  }
}
