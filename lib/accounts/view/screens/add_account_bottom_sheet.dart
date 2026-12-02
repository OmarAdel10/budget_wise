import 'dart:async';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view/widgets/account_expiry_date_field.dart';
import 'package:budget_wise/accounts/view/widgets/account_name_input.dart';
import 'package:budget_wise/accounts/view/widgets/card_type_selector.dart';
import 'package:budget_wise/accounts/view/widgets/account_type_selection.dart';
import 'package:budget_wise/accounts/view/widgets/account_wallet_provider_field.dart';
import 'package:budget_wise/accounts/data/models/card_brand.dart';
import 'package:budget_wise/accounts/view/widgets/karat_picker.dart';
import 'package:budget_wise/accounts/view/widgets/labeled_toggle.dart';
import 'package:budget_wise/shared/widgets/card_number_formatter.dart';
import 'package:budget_wise/accounts/view_model/account_event.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:budget_wise/shared/utils/app_toast.dart';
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

enum _AccountField {
  name,
  currency,
  balance,
  cardNumber,
  expiry,
  creditLimit,
  dueDay,
  provider,
  phone,
  weight,
  currentPrice,
  purchasePrice,
  iban,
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
  final ValueNotifier<double> _utilizationValue = ValueNotifier(0.0);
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
  static const _validationDelay = Duration(milliseconds: 150);
  final _revealedFields = <_AccountField>{};
  final _validationTimers = <_AccountField, Timer>{};

  late final _textFields = {
    _AccountField.name: accountNameController,
    _AccountField.balance: balanceController,
    _AccountField.cardNumber: cardFullNumberController,
    _AccountField.expiry: expiryController,
    _AccountField.creditLimit: creditLimitController,
    _AccountField.dueDay: _paymentDueDayController,
    _AccountField.phone: phoneNumberController,
    _AccountField.weight: weightController,
    _AccountField.currentPrice: currentPriceController,
    _AccountField.purchasePrice: purchasePriceController,
    _AccountField.iban: bankAccountNumberController,
  };

  bool get isCard => _selectedAccount.value == AccountType.card;
  bool get isCredit => isCard && _selectedCardSubtype.value == 'credit';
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
    for (final selector in [
      _selectedAccount,
      _selectedCardSubtype,
      _selectedCurrency,
      _selectedWalletProvider,
      _hasBankAccount,
    ]) {
      selector.addListener(_onSelectionChanged);
    }
    balanceController.addListener(_updateUtilization);
    creditLimitController.addListener(_updateUtilization);
  }

  Set<_AccountField> get _activeFields => {
    _AccountField.name,
    _AccountField.currency,
    if (!isGold) _AccountField.balance,
    if (isCard) ...[
      _AccountField.cardNumber,
      _AccountField.expiry,
      if (!isPrepaid && _hasBankAccount.value) _AccountField.iban,
      if (isCredit) ...[_AccountField.creditLimit, _AccountField.dueDay],
    ],
    if (isWallet) ...[_AccountField.provider, _AccountField.phone],
    if (isGold) ...[
      _AccountField.weight,
      _AccountField.currentPrice,
      _AccountField.purchasePrice,
    ],
  };

  void _onSelectionChanged() {
    final active = _activeFields;
    for (final field in _validationTimers.keys.toList()) {
      if (!active.contains(field)) _validationTimers.remove(field)?.cancel();
    }
    setState(() => _revealedFields.retainAll(active));
  }

  void _scheduleValidation(_AccountField field) {
    _validationTimers.remove(field)?.cancel();
    _validationTimers[field] = Timer(_validationDelay, () => _reveal(field));
    setState(() => _revealedFields.remove(field));
  }

  void _reveal(_AccountField field) {
    if (!mounted || !_activeFields.contains(field)) return;
    _validationTimers.remove(field)?.cancel();
    setState(() => _revealedFields.add(field));
  }

  Widget _validateOnBlur(_AccountField field, Widget child) => Focus(
    key: ValueKey(field),
    canRequestFocus: false,
    onFocusChange: (hasFocus) {
      if (!hasFocus) _reveal(field);
    },
    child: child,
  );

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
    for (final timer in _validationTimers.values) {
      timer.cancel();
    }
    for (final controller in _textFields.values) {
      controller.dispose();
    }
    _selectedAccount.dispose();
    _selectedCardSubtype.dispose();
    _selectedCurrency.dispose();
    _selectedKarat.dispose();
    _isAtmWithdrawalTarget.dispose();
    _isInstaPay.dispose();
    _isDefault.dispose();
    _excludeFromTotals.dispose();
    _hideFromNetWorth.dispose();
    _updatePriceAutomatically.dispose();
    _hasBankAccount.dispose();
    _utilizationValue.dispose();
    _selectedWalletProvider.dispose();
    _walletProviderTitleNotifier.dispose();
    _walletProviderIconNotifier.dispose();
    _walletProviderIsSelectedNotifier.dispose();
    _currencyTitleNotifier.dispose();
    _currencyIconNotifier.dispose();
    _currencyIsSelectedNotifier.dispose();
    super.dispose();
  }

  String? _validationError(_AccountField field) {
    final text = _textFields[field]?.text.trim() ?? '';
    double? number() => double.tryParse(text.replaceAll(',', ''));
    String? positive(String required, String invalid, {bool optional = false}) {
      if (text.isEmpty) return optional ? null : required;
      final value = number();
      return value == null || !value.isFinite || value <= 0 ? invalid : null;
    }

    switch (field) {
      case _AccountField.name:
        if (text.isEmpty) return 'Account name is required';
        return text.length < 3
            ? 'Account name must be at least 3 characters'
            : null;
      case _AccountField.currency:
        return (_selectedCurrency.value ?? '').isEmpty
            ? 'Currency is required'
            : null;
      case _AccountField.balance:
        final balance = number();
        if (text.isEmpty) return 'Balance is required';
        if (balance == null || !balance.isFinite) {
          return 'Enter a valid balance';
        }
        return balance < 0 ? 'Balance cannot be negative' : null;
      case _AccountField.cardNumber:
        if (text.isEmpty) return 'Card number is required';
        final digits = text.replaceAll(RegExp(r'\D'), '');
        return digits.length != 16
            ? 'Card number must be 16 digits (currently ${digits.length})'
            : null;
      case _AccountField.expiry:
        if (text.isEmpty) return 'Expiry date is required (MM/YY)';
        if (!RegExp(r'^\d{2}/\d{2}$').hasMatch(text)) {
          return 'Invalid expiry format (MM/YY)';
        }
        final month = int.parse(text.substring(0, 2));
        final year = 2000 + int.parse(text.substring(3));
        if (month < 1 || month > 12) return 'Invalid expiry date';
        return DateTime(year, month + 1).isAfter(DateTime.now())
            ? null
            : 'Card has expired';
      case _AccountField.creditLimit:
        return positive(
          'Credit limit is required',
          'Credit limit must be greater than 0',
        );
      case _AccountField.dueDay:
        if (text.isEmpty) return 'Payment due day is required';
        final day = int.tryParse(text);
        return day == null || day < 1 || day > 31
            ? 'Payment due day must be 1–31'
            : null;
      case _AccountField.provider:
        return (_selectedWalletProvider.value ?? '').isEmpty
            ? 'Wallet provider is required'
            : null;
      case _AccountField.phone:
        if (text.isEmpty) return 'Phone number is required';
        if (!RegExp(r'^\d+$').hasMatch(text)) {
          return 'Phone number must contain only digits';
        }
        if (text.length < 10) return 'Phone number must be at least 10 digits';
        return switch (_selectedWalletProvider.value) {
          'vodafone' when !text.startsWith('010') =>
            'Vodafone Cash numbers start with 010',
          'etisalat' when !text.startsWith('011') =>
            'Etisalat Cash numbers start with 011',
          'orange' when !text.startsWith('012') =>
            'Orange Cash numbers start with 012',
          'we' when !text.startsWith('012') && !text.startsWith('015') =>
            'WE Pay numbers start with 012 or 015',
          _ => null,
        };
      case _AccountField.weight:
        return positive('Weight is required', 'Weight must be greater than 0');
      case _AccountField.currentPrice:
        return positive(
          'Current price per gram is required',
          'Price must be greater than 0',
        );
      case _AccountField.purchasePrice:
        return positive(
          '',
          'Purchase price must be greater than 0',
          optional: true,
        );
      case _AccountField.iban:
        if (text.isEmpty) return 'IBAN is required';
        return RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{10,30}$').hasMatch(text)
            ? null
            : 'Invalid IBAN format';
    }
  }

  String? _visibleError(_AccountField field) =>
      _revealedFields.contains(field) ? _validationError(field) : null;

  bool _visiblyValid(_AccountField field) =>
      _revealedFields.contains(field) && _validationError(field) == null;

  bool get _canSave => _activeFields.every(
    (field) =>
        !_validationTimers.containsKey(field) &&
        _validationError(field) == null,
  );

  void _showSaveBlocked() {
    final waitingForValidation = _activeFields.every(
      (field) => _validationError(field) == null,
    );
    AppToast.show(
      context,
      type: waitingForValidation ? AppToastType.info : AppToastType.error,
      title: waitingForValidation
          ? context.l10n.loading
          : context.l10n.pleaseFillRequiredFields,
      description: _activeFields.map(_visibleError).nonNulls.firstOrNull,
    );
  }

  void _saveAccount() {
    if (!_canSave) {
      _showSaveBlocked();
      return;
    }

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
      if (!isPrepaid && _hasBankAccount.value) {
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
        _validateOnBlur(
          _AccountField.balance,
          BalanceInputWithCurrency.initialBalance(
            fieldCustomTitle: "Initial Balance *",
            balanceController: balanceController,
            onChanged: (_) => _scheduleValidation(_AccountField.balance),
            selectedCurrency: _selectedCurrency,
            currencyTitleNotifier: _currencyTitleNotifier,
            currencyIconNotifier: _currencyIconNotifier,
            currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
            currencyIconBackgroundColor: AppColors.primaryAccent,
            errorText: _visibleError(_AccountField.balance),
            isValid: _visiblyValid(_AccountField.balance),
            onCurrencyPickerClosed: () => _reveal(_AccountField.currency),
            currencyErrorText: _visibleError(_AccountField.currency),
          ),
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
        _validateOnBlur(
          _AccountField.cardNumber,
          CustomTextField(
            controller: cardFullNumberController,
            onChanged: (_) => _scheduleValidation(_AccountField.cardNumber),
            hintText: '1234 5678 9012 3456',
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(16),
              CardNumberFormatter(),
            ],
            suffixText: _detectedCardBrandLabel,
            errorText: _visibleError(_AccountField.cardNumber),
            isValid: _visiblyValid(_AccountField.cardNumber),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Card Expiry *'),
        _validateOnBlur(
          _AccountField.expiry,
          AccountExpiryDateField(
            expiryController: expiryController,
            onChanged: (_) => _scheduleValidation(_AccountField.expiry),
            errorText: _visibleError(_AccountField.expiry),
            isValid: _visiblyValid(_AccountField.expiry),
          ),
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
                  _validateOnBlur(
                    _AccountField.iban,
                    CustomTextField(
                      controller: bankAccountNumberController,
                      onChanged: (_) => _scheduleValidation(_AccountField.iban),
                      hintText: 'EG 380019xxxxxxxxxx002',
                      errorText: _visibleError(_AccountField.iban),
                      isValid: _visiblyValid(_AccountField.iban),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        if (isCredit) ...[
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Credit Limit *'),
          _validateOnBlur(
            _AccountField.creditLimit,
            BalanceInputWithCurrency(
              hasDecoration: false,
              hasPadding: false,
              hasTitle: false,
              balanceController: creditLimitController,
              onChanged: (_) => _scheduleValidation(_AccountField.creditLimit),
              selectedCurrency: _selectedCurrency,
              currencyTitleNotifier: _currencyTitleNotifier,
              currencyIconNotifier: _currencyIconNotifier,
              currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
              currencyIconBackgroundColor: AppColors.primaryAccent,
              errorText: _visibleError(_AccountField.creditLimit),
              isValid: _visiblyValid(_AccountField.creditLimit),
              onCurrencyPickerClosed: () => _reveal(_AccountField.currency),
              currencyErrorText: _visibleError(_AccountField.currency),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Available Balance *'),
          _validateOnBlur(
            _AccountField.balance,
            BalanceInputWithCurrency(
              hasDecoration: false,
              hasPadding: false,
              hasTitle: false,
              hasCurrencyPrefix: false,
              suffixText: _selectedCurrency.value,
              balanceController: balanceController,
              onChanged: (_) => _scheduleValidation(_AccountField.balance),
              selectedCurrency: _selectedCurrency,
              errorText: _visibleError(_AccountField.balance),
              isValid: _visiblyValid(_AccountField.balance),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (isCredit) ...[
            const SizedBox(height: AppSpacing.sm),
            _buildCreditUtilizationBar(),
          ],
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Payment Due Day *'),
          _validateOnBlur(
            _AccountField.dueDay,
            CustomTextField(
              controller: _paymentDueDayController,
              onChanged: (_) => _scheduleValidation(_AccountField.dueDay),
              hintText: 'Day of month: 25',
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              errorText: _visibleError(_AccountField.dueDay),
              isValid: _visiblyValid(_AccountField.dueDay),
            ),
          ),
        ],
        if (!isCredit) ...[
          const SizedBox(height: AppSpacing.lg),
          _buildSectionLabel('Available Balance *'),
          _validateOnBlur(
            _AccountField.balance,
            BalanceInputWithCurrency(
              hasDecoration: false,
              hasPadding: false,
              hasTitle: false,
              balanceController: balanceController,
              onChanged: (_) => _scheduleValidation(_AccountField.balance),
              selectedCurrency: _selectedCurrency,
              currencyTitleNotifier: _currencyTitleNotifier,
              currencyIconNotifier: _currencyIconNotifier,
              currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
              currencyIconBackgroundColor: AppColors.primaryAccent,
              errorText: _visibleError(_AccountField.balance),
              isValid: _visiblyValid(_AccountField.balance),
              onCurrencyPickerClosed: () => _reveal(_AccountField.currency),
              currencyErrorText: _visibleError(_AccountField.currency),
            ),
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
          onPickerClosed: () => _reveal(_AccountField.provider),
          errorText: _visibleError(_AccountField.provider),
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Phone Number *'),
        _validateOnBlur(
          _AccountField.phone,
          CustomTextField(
            controller: phoneNumberController,
            onChanged: (_) => _scheduleValidation(_AccountField.phone),
            hintText: '01xxxxxxxxx',
            keyboardType: TextInputType.phone,
            errorText: _visibleError(_AccountField.phone),
            isValid: _visiblyValid(_AccountField.phone),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Available Balance *'),
        _validateOnBlur(
          _AccountField.balance,
          BalanceInputWithCurrency(
            hasDecoration: false,
            hasTitle: false,
            hasPadding: false,
            balanceController: balanceController,
            onChanged: (_) => _scheduleValidation(_AccountField.balance),
            selectedCurrency: _selectedCurrency,
            currencyTitleNotifier: _currencyTitleNotifier,
            currencyIconNotifier: _currencyIconNotifier,
            currencyIsSelectedNotifier: _currencyIsSelectedNotifier,
            currencyIconBackgroundColor: AppColors.primaryAccent,
            errorText: _visibleError(_AccountField.balance),
            isValid: _visiblyValid(_AccountField.balance),
            onCurrencyPickerClosed: () => _reveal(_AccountField.currency),
            currencyErrorText: _visibleError(_AccountField.currency),
          ),
        ),
      ],
    );
  }

  Widget _buildGoldFields() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionLabel('Weight (grams) *'),
        _validateOnBlur(
          _AccountField.weight,
          CustomTextField(
            controller: weightController,
            onChanged: (_) => _scheduleValidation(_AccountField.weight),
            hintText: '0.0',
            label: '',
            keyboardType: TextInputType.number,
            errorText: _visibleError(_AccountField.weight),
            isValid: _visiblyValid(_AccountField.weight),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        _buildSectionLabel('Karat *'),
        KaratPicker(
          value: _selectedKarat.value,
          onChanged: (v) => setState(() => _selectedKarat.value = v),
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
        _validateOnBlur(
          _AccountField.currentPrice,
          CustomTextField(
            controller: currentPriceController,
            onChanged: (_) => _scheduleValidation(_AccountField.currentPrice),
            hintText: '80.00',
            label: '',
            keyboardType: TextInputType.number,
            errorText: _visibleError(_AccountField.currentPrice),
            isValid: _visiblyValid(_AccountField.currentPrice),
          ),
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
        _validateOnBlur(
          _AccountField.purchasePrice,
          CustomTextField(
            controller: purchasePriceController,
            onChanged: (_) => _scheduleValidation(_AccountField.purchasePrice),
            hintText: '70.00',
            label: '',
            keyboardType: TextInputType.number,
            errorText: _visibleError(_AccountField.purchasePrice),
            isValid: _visiblyValid(_AccountField.purchasePrice),
          ),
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
          barColor = AppColors.danger;
        } else if (clamped < 0.7) {
          barColor = AppColors.categoryYellow;
        } else {
          barColor = AppColors.primaryAccent;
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

  Widget _buildSaveButton() {
    final canSave = _canSave;
    final hasError = _activeFields.any((field) => _visibleError(field) != null);
    final color = canSave
        ? AppColors.primaryAccent
        : hasError
        ? AppColors.danger
        : Colors.white;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        boxShadow: canSave || hasError
            ? [BoxShadow(color: color.withValues(alpha: 0.08), blurRadius: 6)]
            : null,
      ),
      child: IconButton(
        tooltip: canSave
            ? context.l10n.saveChanges
            : context.l10n.pleaseFillRequiredFields,
        onPressed: canSave ? _saveAccount : _showSaveBlocked,
        style: canSave
            ? null
            : IconButton.styleFrom(
                enabledMouseCursor: SystemMouseCursors.basic,
                splashFactory: NoSplash.splashFactory,
              ),
        icon: Icon(PhosphorIconsRegular.check, size: 20, color: color),
      ),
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
            actions: [_buildSaveButton()],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: SingleChildScrollView(
              controller: widget.scrollController,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _validateOnBlur(
                    _AccountField.name,
                    AccountNameInput(
                      accountNameController: accountNameController,
                      onChanged: (_) => _scheduleValidation(_AccountField.name),
                      errorText: _visibleError(_AccountField.name),
                      isValid: _visiblyValid(_AccountField.name),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  AccountTypeSelection(
                    selectedAccount: _selectedAccount,
                    onAccountTypeSelected: (type) {
                      _selectedAccount.value = type;
                      _isInstaPay.value = false;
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
