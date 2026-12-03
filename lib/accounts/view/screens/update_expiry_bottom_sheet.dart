import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:budget_wise/shared/widgets/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class UpdateExpiryBottomSheet extends StatefulWidget {
  final String currentExpiry;
  final ValueChanged<String> onExpiryUpdated;
  const UpdateExpiryBottomSheet({
    super.key,
    required this.currentExpiry,
    required this.onExpiryUpdated,
  });

  @override
  State<UpdateExpiryBottomSheet> createState() =>
      _UpdateExpiryBottomSheetState();
}

class _UpdateExpiryBottomSheetState extends State<UpdateExpiryBottomSheet> {
  final TextEditingController _expiryController = TextEditingController();
  final ValueNotifier<bool> _isValid = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _expiryController.text = widget.currentExpiry;
    _expiryController.addListener(_validate);
    _validate();
  }

  @override
  void dispose() {
    _expiryController.removeListener(_validate);
    _expiryController.dispose();
    _isValid.dispose();
    super.dispose();
  }

  void _validate() {
    final text = _expiryController.text;
    final isValid = _isValidExpiry(text);
    if (_isValid.value != isValid) {
      _isValid.value = isValid;
    }
  }

  bool _isValidExpiry(String text) {
    if (text.length != 5) return false;
    final parts = text.split('/');
    if (parts.length != 2) return false;
    final month = int.tryParse(parts[0]);
    final year = int.tryParse(parts[1]);
    if (month == null || year == null) return false;
    if (month < 1 || month > 12) return false;
    final now = DateTime.now();
    final expiryYear = 2000 + year;
    if (expiryYear < now.year) return false;
    if (expiryYear == now.year && month < now.month) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.5,
      decoration: const BoxDecoration(
        color: AppColors.primaryBackground,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.radiusXl),
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BottomSheetService.header(
            title: context.l10n.updateExpiryTitle,
            actions: [
              ValueListenableBuilder<bool>(
                valueListenable: _isValid,
                builder: (context, isValid, _) {
                  return IconButton(
                    onPressed: isValid ? _save : null,
                    icon: const Icon(
                      PhosphorIconsRegular.check,
                      size: 20,
                      color: AppColors.primaryAccent,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Current: ${widget.currentExpiry}',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('New Expiry'),
          CustomTextField(
            controller: _expiryController,
            hintText: 'MM/YY',
            label: '',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(5),
              _ExpiryFormatter(),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ValueListenableBuilder<bool>(
            valueListenable: _isValid,
            builder: (context, isValid, _) {
              return Text(
                isValid
                    ? 'Valid future date'
                    : 'Please enter a valid future date',
                style: AppTextStyles.bodySmall.copyWith(
                  color: isValid ? AppColors.income : AppColors.expense,
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  void _save() {
    widget.onExpiryUpdated(_expiryController.text);
    if (Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        text,
        style: AppTextStyles.bodyMedium.copyWith(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
      ),
    );
  }
}

class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) return newValue;

    final digits = text.replaceAll(RegExp(r'\D'), '');
    final formatted = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i == 2) formatted.write('/');
      formatted.write(digits[i]);
    }

    return newValue.copyWith(
      text: formatted.toString(),
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
