import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view/widgets/account_bank_name_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_card_number_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_expiry_date_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_name_input.dart';
import 'package:budget_wise/accounts/view/widgets/account_phone_number_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_wallet_provider_field.dart';
import 'package:budget_wise/accounts/utils/card_validation_mixin.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:flutter/material.dart';

class AccountBasicInfoCard extends StatelessWidget {
  final AccountType accountType;
  final TextEditingController accountNameController;
  final TextEditingController cardNumberController;
  final TextEditingController expiryController;
  final TextEditingController? phoneNumberController;
  final ValueNotifier<String?> selectedBankNameNotifier;
  final ValueNotifier<List<String>?> selectedBankSenderIdsNotifier;
  final ValueNotifier<String?> selectedWalletProviderNotifier;
  final ValueNotifier<String> walletProviderTitleNotifier;
  final ValueNotifier<IconData> walletProviderIconNotifier;
  final ValueNotifier<bool> walletProviderIsSelectedNotifier;
  final CardValidationMixin cardValidationMixin;

  const AccountBasicInfoCard({
    super.key,
    required this.accountType,
    required this.accountNameController,
    required this.cardNumberController,
    required this.expiryController,
    required this.selectedBankNameNotifier,
    required this.selectedBankSenderIdsNotifier,
    required this.selectedWalletProviderNotifier,
    required this.walletProviderTitleNotifier,
    required this.walletProviderIconNotifier,
    required this.walletProviderIsSelectedNotifier,
    required this.cardValidationMixin,
    this.phoneNumberController,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AccountNameInput(
            accountNameController: accountNameController,
            hasPadding: false,
          ),
          if (accountType == AccountType.card) ...[
            const SizedBox(height: AppSpacing.md),
            AccountBankNameField(
              selectedBankName: selectedBankNameNotifier,
              onBankSelected: (bankName, senderIds) {
                selectedBankNameNotifier.value = bankName;
                selectedBankSenderIdsNotifier.value = senderIds;
              },
              hasPadding: false,
            ),
            const SizedBox(height: AppSpacing.md),
            AccountCardNumberField(
              cardNumberController: cardNumberController,
              isCardValid: cardValidationMixin.isCardValidNotifier,
              onValidateCardNumber: cardValidationMixin.validateCardNumber,
              determineCardType: cardValidationMixin.determineCardType,
              hasPadding: false,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                AccountExpiryDateField(
                  expiryController: expiryController,
                  isExpiryValid: cardValidationMixin.isExpiryValidNotifier,
                  onValidateExpiryDate: cardValidationMixin.validateExpiryDate,
                  hasPadding: false,
                ),
              ],
            ),
          ] else if (accountType == AccountType.wallet) ...[
            const SizedBox(height: AppSpacing.md),
            AccountWalletProviderField(
              iconBackgroundColor: AppColors.categoryPink,
              selectedWalletProviderNotifier: selectedWalletProviderNotifier,
              titleNotifier: walletProviderTitleNotifier,
              iconNotifier: walletProviderIconNotifier,
              isSelectedNotifier: walletProviderIsSelectedNotifier,
            ),
            const SizedBox(height: AppSpacing.md),
            AccountPhoneNumberField(
              phoneNumberController: phoneNumberController!,
            ),
          ],
        ],
      ),
    );
  }
}
