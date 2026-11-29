import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view/widgets/account_expiry_date_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_name_input.dart';
import 'package:budget_wise/accounts/view/widgets/card_type_selector.dart';
import 'package:budget_wise/accounts/view/widgets/account_type_selection.dart';
import 'package:budget_wise/accounts/view/widgets/account_wallet_provider_field.dart';
import 'package:budget_wise/accounts/data/models/card_brand.dart';
import 'package:budget_wise/accounts/view/widgets/karat_picker.dart';
import 'package:budget_wise/accounts/view/widgets/labeled_toggle.dart';
import 'package:budget_wise/accounts/view_model/account_event.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:budget_wise/shared/widgets/balance_input_with_currency.dart';
import 'package:budget_wise/shared/widgets/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class AddAccountBottomSheet extends StatefulWidget {
  final ScrollController scrollController;
  const AddAccountBottomSheet({super.key, required this.scrollController});

  @override
  State<AddAccountBottomSheet> createState() => _AddAccountBottomSheetState();
}

class _AddAccountBottomSheetState extends State<AddAccountBottomSheet> {
  final TextEditingController accountNameController = TextEditingController();
  final TextEditingController balanceController = TextEditingController(
    text: '0.00',
  );
  final TextEditingController bankAccountNumberController =
      TextEditingController();
  final TextEditingController cardFullNumberController =
      TextEditingController();
  final TextEditingController expiryController = TextEditingController();
  final TextEditingController creditLimitController = TextEditingController();
  final TextEditingController phoneNumberController = TextEditingController();
  final TextEditingController weightController = TextEditingController();
  final TextEditingController currentPriceController = TextEditingController();
  final TextEditingController purchasePriceController = TextEditingController();
  final TextEditingController _paymentDueDayController = TextEditingController(
    text: '25',
  );

  final ValueNotifier<AccountType> _selectedAccount = ValueNotifier(
    AccountType.cash,
  );
  final ValueNotifier<String?> _selectedCurrency = ValueNotifier(null);
  final ValueNotifier<String> _selectedCardSubtype = ValueNotifier('credit');
  final ValueNotifier<String> _selectedKarat = ValueNotifier('21K');
  final ValueNotifier<bool> _isAtmWithdrawalTarget = ValueNotifier(false);
  final ValueNotifier<bool> _isInstaPay = ValueNotifier(false);
  final ValueNotifier<bool> _isDefault = ValueNotifier(false);
  final ValueNotifier<bool> _excludeFromTotals = ValueNotifier(false);
  final ValueNotifier<bool> _hideFromNetWorth = ValueNotifier(false);
  final ValueNotifier<bool> _updatePriceAutomatically = ValueNotifier(true);
  final ValueNotifier<bool> _hasBankAccount = ValueNotifier(false);
  final ValueNotifier<bool> _isExpiryValid = ValueNotifier(true);
  final ValueNotifier<double> _utilizationValue = ValueNotifier(0.0);
  final ValueNotifier<bool> _isFormValid = ValueNotifier(false);
  final ValueNotifier<String?> _selectedWalletProvider = ValueNotifier(null);
  final ValueNotifier<String> _walletProviderTitleNotifier = ValueNotifier(
    'Select Provider',
  );
  final ValueNotifier<IconData> _walletProviderIconNotifier = ValueNotifier(
    PhosphorIconsRegular.deviceMobile,
  );
  final ValueNotifier<bool> _walletProviderIsSelectedNotifier = ValueNotifier(
    false,
  );
  final ValueNotifier<String> _currencyTitleNotifier = ValueNotifier(
    'Select Currency',
  );
  final ValueNotifier<IconData> _currencyIconNotifier = ValueNotifier(
    PhosphorIconsRegular.deviceMobile,
  );
  final ValueNotifier<bool> _currencyIsSelectedNotifier = ValueNotifier(false);

  bool get isCard => _selectedAccount.value == AccountType.card;
  bool get isCredit => _selectedCardSubtype.value == 'credit';
  bool get isPrepaid => _selectedCardSubtype.value == 'prepaid';
  bool get isWallet => _selectedAccount.value == AccountType.wallet;
  bool get isGold => _selectedAccount.value == AccountType.gold;
  bool get isCash => _selectedAccount.value == AccountType.cash;

  @override
  void initState() {
    super.initState();
    final isThereDefault = context.read<AccountBloc>().state.accountsList.any(
      (acc) => acc.isDefault == true,
    );
    final isThereAtmWithdrawalTarget = context
        .read<AccountBloc>()
        .state
        .accountsList
        .any((acc) => acc.isAtmWithdrawalTarget == true);
    _isDefault.value = !isThereDefault;
    _isAtmWithdrawalTarget.value = !isThereAtmWithdrawalTarget;
    _selectedCurrency.value = context
        .read<SettingsBloc>()
        .state
        .model
        .defaultCurrency;
    _selectedKarat.value = '21K';
    _isInstaPay.value = (!isCredit && isCard);
    _updateFormValidity();

    _selectedAccount.addListener(_onSelectionChanged);
    _selectedCardSubtype.addListener(_onSelectionChanged);
    weightController.addListener(_onGoldInputChanged);
    currentPriceController.addListener(_onGoldInputChanged);
    purchasePriceController.addListener(_onGoldInputChanged);

    accountNameController.addListener(_updateFormValidity);
    balanceController.addListener(_updateFormValidity);
    expiryController.addListener(_onExpiryChanged);
    creditLimitController.addListener(_updateFormValidity);
    creditLimitController.addListener(_updateUtilization);
    balanceController.addListener(_updateUtilization);
    _paymentDueDayController.addListener(_updateFormValidity);
  }

  void _onSelectionChanged() {
    setState(() {});
  }

  void _onGoldInputChanged() {
    setState(() {});
  }

  void _onExpiryChanged() {
    _validateExpiryDate(expiryController.text);
    _updateFormValidity();
  }

  void _validateExpiryDate(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || trimmed.length != 5) {
      _isExpiryValid.value = false;
      return;
    }
    final parts = trimmed.split('/');
    if (parts.length != 2) {
      _isExpiryValid.value = false;
      return;
    }
    final month = int.tryParse(parts[0]);
    final year = int.tryParse(parts[1]);
    if (month == null || year == null || month < 1 || month > 12) {
      _isExpiryValid.value = false;
      return;
    }
    final now = DateTime.now();
    final expiryYear = 2000 + year;
    final expiryDate = DateTime(expiryYear, month + 1, 0); // last day of month
    _isExpiryValid.value = expiryDate.isAfter(now);
  }

  void _updateUtilization() {
    final creditLimit =
        double.tryParse(creditLimitController.text.replaceAll(',', '')) ?? 0.0;
    final balance =
        double.tryParse(balanceController.text.replaceAll(',', '')) ?? 0.0;

    final utilization = creditLimit > 0
        ? (creditLimit - balance) / creditLimit
        : 0.0;

    _utilizationValue.value = utilization.clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    accountNameController.dispose();
    balanceController.dispose();
    bankAccountNumberController.dispose();
    cardFullNumberController.dispose();
    expiryController.dispose();
    creditLimitController.dispose();
    phoneNumberController.dispose();
    _paymentDueDayController.dispose();
    weightController.removeListener(_onGoldInputChanged);
    currentPriceController.removeListener(_onGoldInputChanged);
    purchasePriceController.removeListener(_onGoldInputChanged);
    accountNameController.removeListener(_updateFormValidity);
    balanceController.removeListener(_updateFormValidity);
    _selectedAccount.removeListener(_onSelectionChanged);
    _selectedCardSubtype.removeListener(_onSelectionChanged);
    _isAtmWithdrawalTarget.dispose();
    _isInstaPay.dispose();
    _isDefault.dispose();
    _excludeFromTotals.dispose();
    _hideFromNetWorth.dispose();
    _updatePriceAutomatically.dispose();
    _hasBankAccount.dispose();
    _isExpiryValid.dispose();
    _utilizationValue.dispose();
    _selectedWalletProvider.dispose();
    _walletProviderTitleNotifier.dispose();
    _walletProviderIconNotifier.dispose();
    _walletProviderIsSelectedNotifier.dispose();
    _currencyTitleNotifier.dispose();
    _currencyIconNotifier.dispose();
    _currencyIsSelectedNotifier.dispose();
    _isFormValid.dispose();
    super.dispose();
  }

  void _updateFormValidity() {
    final name = accountNameController.text.trim();
    final currency = _selectedCurrency.value;
    final balanceText = balanceController.text.trim();
    final balance = double.tryParse(balanceText.replaceAll(',', ''));

    bool valid = name.isNotEmpty && currency != null && currency.isNotEmpty;

    if (isGold) {
      final weight = double.tryParse(weightController.text.replaceAll(',', ''));
      final price = double.tryParse(
        currentPriceController.text.replaceAll(',', ''),
      );
      valid =
          valid && weight != null && weight > 0 && price != null && price > 0;
    } else {
      valid = valid && balance != null;

      if (isCard) {
        final fullNumber = cardFullNumberController.text.trim();
        final expiry = expiryController.text.trim();
        valid =
            valid &&
            fullNumber.length >= 4 &&
            expiry.length == 5 &&
            _isExpiryValid.value;

        if (isCredit) {
          final creditLimit = double.tryParse(
            creditLimitController.text.replaceAll(',', ''),
          );
          final dueDay = int.tryParse(_paymentDueDayController.text);
          valid =
              valid &&
              creditLimit != null &&
              creditLimit > 0 &&
              dueDay != null &&
              dueDay >= 1 &&
              dueDay <= 31;
        }
      }

      if (isWallet) {
        final phone = phoneNumberController.text.trim();
        final provider = _selectedWalletProvider.value ?? '';
        valid =
            valid &&
            provider.isNotEmpty &&
            phone.length >= 10 &&
            _isValidWalletPhoneForProvider(provider, phone);
      }
    }

    _isFormValid.value = valid;
  }

  bool _isValidWalletPhoneForProvider(String provider, String phone) {
    if (phone.length < 10) return false;
    if (provider == 'Vodafone Cash') {
      return phone.startsWith('010');
    }
    if (provider == 'Etisalat Cash') {
      return phone.startsWith('011');
    }
    if (provider == 'Orange Cash' || provider == 'WE Pay') {
      return phone.startsWith('012');
    }
    return true;
  }

  void _saveAccount() {
    if (!_isFormValid.value) return;

    final balance =
        double.tryParse(balanceController.text.replaceAll(',', '')) ?? 0.0;

    final commonFields = <String, dynamic>{
      'accountType': _selectedAccount.value.name,
      'title': accountNameController.text.trim(),
      'accountIconCodePoint': _getAccountIcon().codePoint,
      'accountIconFontFamily': _getAccountIcon().fontFamily,
      'accountIconFontPackage': _getAccountIcon().fontPackage,
      'initialBalance': isGold
          ? double.tryParse(weightController.text.replaceAll(',', '')) !=
                        null &&
                    double.tryParse(
                          currentPriceController.text.replaceAll(',', ''),
                        ) !=
                        null
                ? double.tryParse(weightController.text.replaceAll(',', ''))! *
                      double.tryParse(
                        currentPriceController.text.replaceAll(',', ''),
                      )! *
                      (int.tryParse(_selectedKarat.value.replaceAll('K', '')) ??
                          21 / 24)
                : 0.0
          : balance,
      'balance': isGold
          ? double.tryParse(weightController.text.replaceAll(',', '')) !=
                        null &&
                    double.tryParse(
                          currentPriceController.text.replaceAll(',', ''),
                        ) !=
                        null
                ? double.tryParse(weightController.text.replaceAll(',', ''))! *
                      double.tryParse(
                        currentPriceController.text.replaceAll(',', ''),
                      )! *
                      (int.tryParse(_selectedKarat.value.replaceAll('K', '')) ??
                          21 / 24)
                : 0.0
          : balance,
      'currency': _selectedCurrency.value!,
      'createdAt': DateTime.now().toIso8601String(),
      'updatedAt': DateTime.now().toIso8601String(),
      'isAtmWithdrawalTarget': _isAtmWithdrawalTarget.value,
      'excludeFromTotals': _excludeFromTotals.value,
      'hideFromNetWorth': _hideFromNetWorth.value,
      'updatePriceAutomatically': _updatePriceAutomatically.value,
      'isDefault': _isDefault.value,
      'isInstaPay': _isInstaPay.value,
    };

    if (isCard) {
      final fullNumber = cardFullNumberController.text.trim();
      final last4 = fullNumber.length >= 4
          ? fullNumber.substring(fullNumber.length - 4)
          : fullNumber;
      commonFields['cardSubtype'] = _selectedCardSubtype.value;
      commonFields['cardBrand'] = _detectedCardBrand(fullNumber);
      commonFields['cardNumber'] = last4;
      commonFields['cardExpiryDate'] = expiryController.text.trim();
      if (_hasBankAccount.value) {
        commonFields['bankAccountNumber'] = bankAccountNumberController.text
            .trim();
      }
    }

    if (isCredit) {
      commonFields['creditLimit'] =
          double.tryParse(creditLimitController.text.replaceAll(',', '')) ??
          0.0;
      commonFields['paymentDueDay'] =
          int.tryParse(_paymentDueDayController.text) ?? 1;
    }

    if (isWallet) {
      commonFields['phoneNumber'] = phoneNumberController.text.trim();
      commonFields['walletProvider'] = _selectedWalletProvider.value;
    }

    if (isGold) {
      commonFields['goldWeight'] =
          double.tryParse(weightController.text.replaceAll(',', '')) ?? 0.0;
      commonFields['goldKarat'] = _selectedKarat.value;
      commonFields['currentPricePerGram'] =
          double.tryParse(currentPriceController.text.replaceAll(',', '')) ??
          0.0;
      commonFields['goldPurchasePricePerGram'] = double.tryParse(
        purchasePriceController.text.replaceAll(',', ''),
      );
    }

    final model = AccountModel.fromMap(commonFields);
    context.read<AccountBloc>().add(AccountEventCreateAccount(model: model));

    if (Navigator.canPop(context)) {
      Navigator.of(context).pop();
    }
  }

  IconData _getAccountIcon() {
    switch (_selectedAccount.value) {
      case AccountType.cash:
        return PhosphorIconsRegular.currencyCircleDollar;
      case AccountType.card:
        return PhosphorIconsRegular.creditCard;
      case AccountType.wallet:
        return PhosphorIconsRegular.deviceMobile;
      case AccountType.gold:
        return PhosphorIconsRegular.coin;
      case AccountType.saving:
        return PhosphorIconsRegular.bank;
    }
  }

  String? _detectedCardBrand([String? fullNumber]) {
    final first4 = (fullNumber ?? cardFullNumberController.text).trim();
    if (first4.isEmpty || first4.length < 4) return null;
    final prefix = int.tryParse(first4);
    if (prefix == null) return null;
    // Visa: starts with 4
    if (first4.startsWith('4')) return CardBrand.visa.name;
    // Mastercard: 51-55, 2221-2720
    final masterCardRegex = RegExp(
      '^(?:5[1-5][0-9]{2}|2(?:2(?:2[1-9]|[3-9][0-9])|[3-6][0-9]{2}|7(?:[01][0-9]|20)))',
    );
    if (masterCardRegex.hasMatch(first4)) {
      return CardBrand.mastercard.name;
    }
    // Meeza: 5xx range (Egyptian scheme)
    if (first4.startsWith('5078')) return CardBrand.mezza.name;
    return null;
  }

  String get _detectedCardBrandLabel {
    final brand = _detectedCardBrand();
    if (brand == null) return '';
    switch (brand) {
      case 'visa':
        return 'Visa';
      case 'mastercard':
        return 'Mastercard';
      case 'mezza':
        return 'Meeza';
      default:
        return '';
    }
  }

  Widget _buildTypeSpecificFields() {
    if (isCash) return _buildCashFields();
    if (isCard) return _buildCardFields();
    if (isWallet) return _buildWalletFields();
    if (isGold) return _buildGoldFields();
    return const SizedBox.shrink();
  }

  Widget _buildCashFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BalanceInputWithCurrency.initialBalance(
          fieldCustomTitle: "Initial Balance *",
          balanceController: balanceController,
          selectedCurrency: _selectedCurrency,
          currencyTitleNotifier: _currencyTitleNotifier,
          currencyIconNotifier: _currencyIconNotifier,
          currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
          currencyIconBackgroundColor: AppColors.primaryAccent,
        ),
        const SizedBox(height: AppSpacing.lg),
        LabeledToggle(
          icon: PhosphorIconsRegular.bank,
          label: 'ATM Withdrawal goes here',
          subtitle: 'Currently set to: —',
          value: _isAtmWithdrawalTarget.value,
          onChanged: (v) => _isAtmWithdrawalTarget.value = v,
          accentColor: AppColors.primaryAccent,
        ),
      ],
    );
  }

  Widget _buildCardFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CardTypeSelector(
          selectedCardType: _selectedCardSubtype,
          onCardTypeSelected: (type) => _selectedCardSubtype.value = type,
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Card Number *'),
        CustomTextField(
          controller: cardFullNumberController,
          hintText: '1234567890123456',
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(16),
          ],
          onChanged: (_) {
            setState(() {});
            _updateFormValidity();
          },
          suffixText: _detectedCardBrandLabel,
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Card Expiry *'),
        AccountExpiryDateField(
          expiryController: expiryController,
          isExpiryValid: _isExpiryValid,
          onValidateExpiryDate: _validateExpiryDate,
        ),
        if (!isPrepaid) ...[
          const SizedBox(height: AppSpacing.lg),
          LabeledToggle(
            icon: PhosphorIconsRegular.bank,
            label: 'Has a Bank Account',
            subtitle: 'Link this card to a bank account for transfers.',
            value: _hasBankAccount.value,
            onChanged: (v) => _hasBankAccount.value = v,
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _hasBankAccount,
            builder: (context, value, child) {
              if (value == false) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: .start,
                children: [
                  const SizedBox(height: AppSpacing.md),
                  _buildSectionLabel('Bank Account Number (IBAN)'),
                  CustomTextField(
                    controller: bankAccountNumberController,
                    hintText: 'EG 380019xxxxxxxxxx002',
                  ),
                ],
              );
            },
          ),
        ],
        if (isCredit) ...[
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Credit Limit *'),
          BalanceInputWithCurrency(
            hasDecoration: false,
            hasPadding: false,
            hasTitle: false,
            balanceController: creditLimitController,
            selectedCurrency: _selectedCurrency,
            currencyTitleNotifier: _currencyTitleNotifier,
            currencyIconNotifier: _currencyIconNotifier,
            currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
            currencyIconBackgroundColor: AppColors.primaryAccent,
          ),
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Available Balance *'),
          BalanceInputWithCurrency(
            hasDecoration: false,
            hasPadding: false,
            hasTitle: false,
            hasCurrencyPrefix: false,
            suffixText: _selectedCurrency.value,
            balanceController: balanceController,
            selectedCurrency: _selectedCurrency,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (isCredit) ...[
            const SizedBox(height: AppSpacing.sm),
            _buildCreditUtilizationBar(),
          ],
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Payment Due Day *'),
          CustomTextField(
            controller: _paymentDueDayController,
            hintText: 'Day of month: 25',
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(2),
            ],
          ),
        ],
        if (!isCredit) ...[
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Available Balance *'),
          BalanceInputWithCurrency(
            hasDecoration: false,
            hasPadding: false,
            hasTitle: false,
            balanceController: balanceController,
            selectedCurrency: _selectedCurrency,
            currencyTitleNotifier: _currencyTitleNotifier,
            currencyIconNotifier: _currencyIconNotifier,
            currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
            currencyIconBackgroundColor: AppColors.primaryAccent,
          ),
          const SizedBox(height: AppSpacing.lg),
          LabeledToggle(
            icon: PhosphorIconsRegular.lightning,
            label: 'InstaPay',
            subtitle: 'Tag this card as InstaPay-eligible for fee tracking.',
            value: _isInstaPay.value,
            onChanged: (v) => _isInstaPay.value = v,
            accentColor: AppColors.subscription,
          ),
        ],
      ],
    );
  }

  Widget _buildWalletFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AccountWalletProviderField(
          iconBackgroundColor: AppColors.categoryPink,
          selectedWalletProviderNotifier: _selectedWalletProvider,
          titleNotifier: _walletProviderTitleNotifier,
          iconNotifier: _walletProviderIconNotifier,
          isSelectedNotifier: _walletProviderIsSelectedNotifier,
          onProviderSelected: (name) {
            _updateFormValidity();
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Phone Number *'),
        CustomTextField(
          controller: phoneNumberController,
          hintText: '01xxxxxxxxx',
          label: '',
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Available Balance *'),
        BalanceInputWithCurrency(
          hasDecoration: false,
          hasTitle: false,
          hasPadding: false,
          balanceController: balanceController,
          selectedCurrency: _selectedCurrency,
          currencyTitleNotifier: _currencyTitleNotifier,
          currencyIconNotifier: _currencyIconNotifier,
          currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
          currencyIconBackgroundColor: AppColors.primaryAccent,
        ),
      ],
    );
  }

  Widget _buildGoldFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel('Weight (grams) *'),
        CustomTextField(
          controller: weightController,
          hintText: '0.0',
          label: '',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Karat *'),
        KaratPicker(
          value: _selectedKarat.value,
          onChanged: (v) => _selectedKarat.value = v,
        ),
        const SizedBox(height: AppSpacing.lg),
        LabeledToggle(
          icon: PhosphorIconsRegular.arrowsClockwise,
          label: 'Update price automatically',
          subtitle:
              'Uses live gold price and refreshes on a schedule. Turn off to set your own current price.',
          value: _updatePriceAutomatically.value,
          onChanged: (v) => _updatePriceAutomatically.value = v,
          accentColor: AppColors.categoryYellow,
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Current Price per Gram *'),
        CustomTextField(
          controller: currentPriceController,
          hintText: '80.00',
          label: '',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Last updated: 6:00 AM today',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Purchase Price per Gram'),
        CustomTextField(
          controller: purchasePriceController,
          hintText: '70.00',
          label: '',
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Enter to see your gain/loss',
          style: AppTextStyles.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildEstimationCard(),
      ],
    );
  }

  Widget _buildEstimationCard() {
    final weight =
        double.tryParse(weightController.text.replaceAll(',', '')) ?? 0.0;
    final price =
        double.tryParse(currentPriceController.text.replaceAll(',', '')) ?? 0.0;
    final karatValue =
        int.tryParse(_selectedKarat.value.replaceAll('K', '')) ?? 21;
    final estimatedValue = weight * price * (karatValue / 24);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.categoryYellow, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: AppColors.categoryYellow.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(
                  PhosphorIconsRegular.coin,
                  size: 16,
                  color: AppColors.categoryYellow,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                '${estimatedValue.toStringAsFixed(2)} EGP',
                style: AppTextStyles.heading2.copyWith(
                  color: AppColors.categoryYellow,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '($weight g × $price EGP/g × $karatValue/24)',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (purchasePriceController.text.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                const Icon(
                  Icons.trending_up,
                  size: 14,
                  color: AppColors.income,
                ),
                const SizedBox(width: 4),
                Text(
                  '+12.3% gain',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.income,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'vs purchase price',
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCreditUtilizationBar() {
    return ValueListenableBuilder<double>(
      valueListenable: _utilizationValue,
      builder: (context, clamped, child) {
        Color barColor;
        if (clamped < 0.3) {
          barColor = AppColors.income;
        } else if (clamped < 0.7) {
          barColor = AppColors.categoryYellow;
        } else {
          barColor = AppColors.expense;
        }

        final percentText = '${(clamped * 100).toStringAsFixed(0)}% utilized';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.borderColor,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: clamped,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 8,
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  percentText,
                  style: AppTextStyles.bodySmall.copyWith(color: barColor),
                ),
              ],
            ),
          ],
        );
      },
    );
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

  Widget _buildCommonToggles() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!isGold) ...[
          LabeledToggle(
            icon: PhosphorIconsRegular.star,
            label: 'Mark as Default Account',
            subtitle: 'New transactions will pre-select this account',
            value: _isDefault.value,
            onChanged: (v) => _isDefault.value = v,
            accentColor: AppColors.primaryAccent,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        LabeledToggle(
          icon: PhosphorIconsRegular.prohibit,
          label: 'Exclude from "All Accounts"',
          subtitle:
              'This account\'s balance won\'t affect net worth calculations',
          value: _excludeFromTotals.value,
          onChanged: (v) => _excludeFromTotals.value = v,
          accentColor: AppColors.primaryAccent,
        ),
        if (isGold) ...[
          const SizedBox(height: AppSpacing.md),
          LabeledToggle(
            icon: PhosphorIconsRegular.eyeSlash,
            label: 'Hide from Net Worth',
            subtitle: 'This account\'s balance won\'t affect net worth',
            value: _hideFromNetWorth.value,
            onChanged: (v) => _hideFromNetWorth.value = v,
            accentColor: AppColors.primaryAccent,
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: AppColors.primaryBackground,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSpacing.lg),
        ),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BottomSheetService.header(
            title: context.l10n.addAccountTitle,
            actions: [
              ValueListenableBuilder<bool>(
                valueListenable: _isFormValid,
                builder: (context, isValid, _) {
                  final hasInput =
                      accountNameController.text.isNotEmpty &&
                      balanceController.text.isNotEmpty;
                  return IconButton(
                    onPressed: isValid ? _saveAccount : null,
                    icon: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        PhosphorIconsRegular.check,
                        size: 20,
                        color: !hasInput
                            ? Colors.white
                            : isValid
                            ? AppColors.danger
                            : AppColors.primaryAccent,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: SingleChildScrollView(
              controller: widget.scrollController,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AccountNameInput(
                    accountNameController: accountNameController,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AccountTypeSelection(
                    selectedAccount: _selectedAccount,
                    onAccountTypeSelected: (type) {
                      _selectedAccount.value = type;
                      if (type == AccountType.card) {
                        _isInstaPay.value = false;
                      } else {
                        _isInstaPay.value = false;
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _buildTypeSpecificFields(),
                  const SizedBox(height: AppSpacing.lg),
                  _buildCommonToggles(),
                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
