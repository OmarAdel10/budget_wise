import 'package:budget_wise/accounts/view/widgets/account_initial_balance_display.dart';
import 'package:budget_wise/accounts/view/widgets/account_phone_number_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_wallet_provider_field.dart';

import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:flutter/material.dart';

class AddAccountPartWallet extends StatelessWidget {
  const AddAccountPartWallet({
    super.key,
    required this.formKey,
    required this.selectedCurrency,
    required this.balanceController,
    required this.phoneNumberController,
    required this.selectedWalletProviderNotifier,
    required this.walletProviderTitleNotifier,
    required this.walletProviderIconNotifier,
    required this.walletProviderIsSelectedNotifier,
  });

  final GlobalKey<FormState> formKey;
  final ValueNotifier<String?> selectedCurrency;
  final TextEditingController balanceController;
  final TextEditingController phoneNumberController;
  final ValueNotifier<String?> selectedWalletProviderNotifier;
  final ValueNotifier<String> walletProviderTitleNotifier;
  final ValueNotifier<IconData> walletProviderIconNotifier;
  final ValueNotifier<bool> walletProviderIsSelectedNotifier;

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AccountInitialBalanceDisplay(
            selectedCurrency: selectedCurrency,
            balanceController: balanceController,
          ),
          const SizedBox(height: AppSpacing.lg),
          AccountWalletProviderField(
            iconBackgroundColor: AppColors.categoryPink,
            selectedWalletProviderNotifier: selectedWalletProviderNotifier,
            titleNotifier: walletProviderTitleNotifier,
            iconNotifier: walletProviderIconNotifier,
            isSelectedNotifier: walletProviderIsSelectedNotifier,
          ),
          const SizedBox(height: AppSpacing.md),
          AccountPhoneNumberField(phoneNumberController: phoneNumberController),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}
