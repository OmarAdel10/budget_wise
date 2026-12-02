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
import 'package:budget_wise/shared/widgets/balance_input_with_currency.dart';
import 'package:budget_wise/shared/widgets/custom_text_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';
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
  final ValueNotifier<bool> _accountNameValid = ValueNotifier(false);
  final ValueNotifier<bool> _currencyValid = ValueNotifier(false);
  final ValueNotifier<bool> _balanceValid = ValueNotifier(false);
  final ValueNotifier<bool> _cardNumberValid = ValueNotifier(false);
  final ValueNotifier<bool> _expiryValidNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _creditLimitValid = ValueNotifier(false);
  final ValueNotifier<bool> _paymentDueDayValid = ValueNotifier(false);
  final ValueNotifier<bool> _walletProviderValid = ValueNotifier(false);
  final ValueNotifier<bool> _phoneValid = ValueNotifier(false);
  final ValueNotifier<bool> _goldWeightValid = ValueNotifier(false);
  final ValueNotifier<bool> _goldPriceValid = ValueNotifier(false);

  // Tracked once the user first interacts with a field; errors only display
  // after a field has been touched so untouched required fields show neutral.
  final ValueNotifier<bool> _accountNameTouched = ValueNotifier(false);
  final ValueNotifier<bool> _balanceTouched = ValueNotifier(false);
  final ValueNotifier<bool> _cardNumberTouched = ValueNotifier(false);
  final ValueNotifier<bool> _creditLimitTouched = ValueNotifier(false);
  final ValueNotifier<bool> _paymentDueDayTouched = ValueNotifier(false);
  final ValueNotifier<bool> _phoneTouched = ValueNotifier(false);
  final ValueNotifier<bool> _ibanTouched = ValueNotifier(false);
  final ValueNotifier<bool> _goldWeightTouched = ValueNotifier(false);
  final ValueNotifier<bool> _goldPriceTouched = ValueNotifier(false);

  final ValueNotifier<String?> _accountNameError = ValueNotifier(null);
  final ValueNotifier<String?> _currencyError = ValueNotifier(null);
  final ValueNotifier<String?> _balanceError = ValueNotifier(null);
  final ValueNotifier<String?> _cardNumberError = ValueNotifier(null);
  final ValueNotifier<String?> _expiryError = ValueNotifier(null);
  final ValueNotifier<String?> _creditLimitError = ValueNotifier(null);
  final ValueNotifier<String?> _paymentDueDayError = ValueNotifier(null);
  final ValueNotifier<String?> _walletProviderError = ValueNotifier(null);
  final ValueNotifier<String?> _phoneError = ValueNotifier(null);
  final ValueNotifier<String?> _goldWeightError = ValueNotifier(null);
  final ValueNotifier<String?> _goldPriceError = ValueNotifier(null);
  final ValueNotifier<bool> _ibanValid = ValueNotifier(false);
  final ValueNotifier<String?> _ibanError = ValueNotifier(null);

  Timer? _accountNameTimer;
  Timer? _balanceTimer;
  Timer? _currencyTimer;
  Timer? _cardNumberTimer;
  Timer? _expiryTimer;
  Timer? _creditLimitTimer;
  Timer? _paymentDueDayTimer;
  Timer? _phoneTimer;
  Timer? _goldWeightTimer;
  Timer? _goldPriceTimer;
  Timer? _ibanTimer;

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

    accountNameController.addListener(_onAccountNameChanged);
    balanceController.addListener(_onBalanceChanged);
    expiryController.addListener(_onExpiryChanged);
    creditLimitController.addListener(_onCreditLimitChanged);
    creditLimitController.addListener(_updateUtilization);
    balanceController.addListener(_updateUtilization);
    _paymentDueDayController.addListener(_onPaymentDueDayChanged);
    cardFullNumberController.addListener(_onCardNumberChanged);
    phoneNumberController.addListener(_onPhoneChanged);
    bankAccountNumberController.addListener(_onIbanChanged);
    weightController.addListener(_onGoldWeightChanged);
    currentPriceController.addListener(_onGoldPriceChanged);
    purchasePriceController.addListener(_updateFormValidity);
  }

  void _onSelectionChanged() {
    setState(() {});
  }

  void _onGoldInputChanged() {
    setState(() {});
  }

  void _onExpiryChanged() {
    _validateExpiryDate(expiryController.text);
    _expiryTimer?.cancel();
    _expiryTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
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

  void _onAccountNameChanged() {
    if (!_accountNameTouched.value) _accountNameTouched.value = true;
    _accountNameTimer?.cancel();
    _accountNameTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
  }

  void _onBalanceChanged() {
    if (!_balanceTouched.value) _balanceTouched.value = true;
    _balanceTimer?.cancel();
    _balanceTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
  }

  void _onCardNumberChanged() {
    if (!_cardNumberTouched.value) _cardNumberTouched.value = true;
    _cardNumberTimer?.cancel();
    _cardNumberTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
  }

  void _onCreditLimitChanged() {
    if (!_creditLimitTouched.value) _creditLimitTouched.value = true;
    _creditLimitTimer?.cancel();
    _creditLimitTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
  }

  void _onPaymentDueDayChanged() {
    if (!_paymentDueDayTouched.value) _paymentDueDayTouched.value = true;
    _paymentDueDayTimer?.cancel();
    _paymentDueDayTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
  }

  void _onPhoneChanged() {
    if (!_phoneTouched.value) _phoneTouched.value = true;
    _phoneTimer?.cancel();
    _phoneTimer = Timer(const Duration(milliseconds: 300), _updateFormValidity);
  }

  void _onIbanChanged() {
    if (!_ibanTouched.value) _ibanTouched.value = true;
    _ibanTimer?.cancel();
    _ibanTimer = Timer(const Duration(milliseconds: 300), _updateFormValidity);
  }

  void _onGoldWeightChanged() {
    if (!_goldWeightTouched.value) _goldWeightTouched.value = true;
    _goldWeightTimer?.cancel();
    _goldWeightTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
  }

  void _onGoldPriceChanged() {
    if (!_goldPriceTouched.value) _goldPriceTouched.value = true;
    _goldPriceTimer?.cancel();
    _goldPriceTimer = Timer(
      const Duration(milliseconds: 300),
      _updateFormValidity,
    );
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
    _accountNameTouched.dispose();
    _balanceTouched.dispose();
    _cardNumberTouched.dispose();
    _creditLimitTouched.dispose();
    _paymentDueDayTouched.dispose();
    _phoneTouched.dispose();
    _ibanTouched.dispose();
    _goldWeightTouched.dispose();
    _goldPriceTouched.dispose();
    _accountNameTimer?.cancel();
    _balanceTimer?.cancel();
    _currencyTimer?.cancel();
    _cardNumberTimer?.cancel();
    _expiryTimer?.cancel();
    _creditLimitTimer?.cancel();
    _paymentDueDayTimer?.cancel();
    _phoneTimer?.cancel();
    _goldWeightTimer?.cancel();
    _goldPriceTimer?.cancel();
    _ibanTimer?.cancel();
    _accountNameValid.dispose();
    _currencyValid.dispose();
    _balanceValid.dispose();
    _cardNumberValid.dispose();
    _expiryValidNotifier.dispose();
    _creditLimitValid.dispose();
    _paymentDueDayValid.dispose();
    _walletProviderValid.dispose();
    _phoneValid.dispose();
    _goldWeightValid.dispose();
    _goldPriceValid.dispose();
    _accountNameError.dispose();
    _currencyError.dispose();
    _balanceError.dispose();
    _cardNumberError.dispose();
    _expiryError.dispose();
    _creditLimitError.dispose();
    _paymentDueDayError.dispose();
    _walletProviderError.dispose();
    _phoneError.dispose();
    _goldWeightError.dispose();
    _goldPriceError.dispose();
    _ibanValid.dispose();
    _ibanError.dispose();
    _isFormValid.dispose();
    super.dispose();
  }

  void _updateFormValidity() {
    final name = accountNameController.text.trim();
    final currency = _selectedCurrency.value;
    final balanceText = balanceController.text.trim();
    final balance = double.tryParse(balanceText.replaceAll(',', ''));

    // Account name validation
    if (name.isEmpty) {
      _accountNameValid.value = false;
      _accountNameError.value = 'Account name is required';
    } else if (name.length < 3) {
      _accountNameValid.value = false;
      _accountNameError.value = 'Account name must be at least 3 characters';
    } else {
      _accountNameValid.value = true;
      _accountNameError.value = null;
    }

    // Currency validation
    if (currency == null || currency.isEmpty) {
      _currencyValid.value = false;
      _currencyError.value = 'Currency is required';
    } else {
      _currencyValid.value = true;
      _currencyError.value = null;
    }

    // Balance validation (for cash, card, wallet)
    if (isGold) {
      _balanceValid.value = true;
      _balanceError.value = null;
    } else {
      if (balance == null) {
        _balanceValid.value = false;
        _balanceError.value = 'Balance is required';
      } else if (balance < 0) {
        _balanceValid.value = false;
        _balanceError.value = 'Balance cannot be negative';
      } else {
        _balanceValid.value = true;
        _balanceError.value = null;
      }
    }

    // Card number validation (card type)
    if (isCard) {
      final fullNumber = cardFullNumberController.text.trim();
      if (fullNumber.isEmpty) {
        _cardNumberValid.value = false;
        _cardNumberError.value = 'Card number is required';
      } else {
        final digitsOnly = fullNumber.replaceAll(RegExp(r'\D'), '');
        if (digitsOnly.length != 16) {
          _cardNumberValid.value = false;
          _cardNumberError.value =
              'Card number must be 16 digits (currently ${digitsOnly.length})';
        } else if (!RegExp(r'^\d+$').hasMatch(digitsOnly)) {
          _cardNumberValid.value = false;
          _cardNumberError.value = 'Card number must contain only digits';
        } else {
          _cardNumberValid.value = true;
          _cardNumberError.value = null;
        }
      }
    } else {
      _cardNumberValid.value = true;
      _cardNumberError.value = null;
    }

    // Card expiry validation (card type)
    if (isCard) {
      final expiry = expiryController.text.trim();
      if (expiry.isEmpty || expiry.length != 5) {
        _expiryValidNotifier.value = false;
        _expiryError.value = 'Expiry date is required (MM/YY)';
      } else {
        final parts = expiry.split('/');
        if (parts.length != 2) {
          _expiryValidNotifier.value = false;
          _expiryError.value = 'Invalid expiry format (MM/YY)';
        } else {
          final month = int.tryParse(parts[0]);
          final year = int.tryParse(parts[1]);
          if (month == null || year == null || month < 1 || month > 12) {
            _expiryValidNotifier.value = false;
            _expiryError.value = 'Invalid expiry date';
          } else {
            final expiryYear = 2000 + year;
            final expiryDate = DateTime(expiryYear, month + 1, 0);
            if (!expiryDate.isAfter(DateTime.now())) {
              _expiryValidNotifier.value = false;
              _expiryError.value = 'Card has expired';
            } else {
              _expiryValidNotifier.value = true;
              _expiryError.value = null;
            }
          }
        }
      }
    } else {
      _expiryValidNotifier.value = true;
      _expiryError.value = null;
    }

    // Credit limit validation (credit cards only)
    if (isCredit) {
      final creditLimit = double.tryParse(
        creditLimitController.text.replaceAll(',', ''),
      );
      if (creditLimit == null) {
        _creditLimitValid.value = false;
        _creditLimitError.value = 'Credit limit is required';
      } else if (creditLimit <= 0) {
        _creditLimitValid.value = false;
        _creditLimitError.value = 'Credit limit must be greater than 0';
      } else {
        _creditLimitValid.value = true;
        _creditLimitError.value = null;
      }
    } else {
      _creditLimitValid.value = true;
      _creditLimitError.value = null;
    }

    // Payment due day validation (credit cards only)
    if (isCredit) {
      final dueDay = int.tryParse(_paymentDueDayController.text);
      if (dueDay == null) {
        _paymentDueDayValid.value = false;
        _paymentDueDayError.value = 'Payment due day is required';
      } else if (dueDay < 1 || dueDay > 31) {
        _paymentDueDayValid.value = false;
        _paymentDueDayError.value = 'Payment due day must be 1-31';
      } else {
        _paymentDueDayValid.value = true;
        _paymentDueDayError.value = null;
      }
    } else {
      _paymentDueDayValid.value = true;
      _paymentDueDayError.value = null;
    }

    // Wallet provider validation
    if (isWallet) {
      final provider = _selectedWalletProvider.value ?? '';
      if (provider.isEmpty) {
        _walletProviderValid.value = false;
        _walletProviderError.value = 'Wallet provider is required';
      } else {
        _walletProviderValid.value = true;
        _walletProviderError.value = null;
      }
    } else {
      _walletProviderValid.value = true;
      _walletProviderError.value = null;
    }

    // Phone number validation (wallet only)
    if (isWallet) {
      final phone = phoneNumberController.text.trim();
      final provider = _selectedWalletProvider.value ?? '';
      if (phone.isEmpty) {
        _phoneValid.value = false;
        _phoneError.value = 'Phone number is required';
      } else if (phone.length < 10) {
        _phoneValid.value = false;
        _phoneError.value = 'Phone number must be at least 10 digits';
      } else if (!RegExp(r'^\d+$').hasMatch(phone)) {
        _phoneValid.value = false;
        _phoneError.value = 'Phone number must contain only digits';
      } else if (!_isValidWalletPhoneForProvider(provider, phone)) {
        _phoneValid.value = false;
        _phoneError.value = _getWalletPhoneErrorMessage(provider);
      } else {
        _phoneValid.value = true;
        _phoneError.value = null;
      }
    } else {
      _phoneValid.value = true;
      _phoneError.value = null;
    }

    // Gold weight validation
    if (isGold) {
      final weight = double.tryParse(weightController.text.replaceAll(',', ''));
      if (weight == null) {
        _goldWeightValid.value = false;
        _goldWeightError.value = 'Weight is required';
      } else if (weight <= 0) {
        _goldWeightValid.value = false;
        _goldWeightError.value = 'Weight must be greater than 0';
      } else {
        _goldWeightValid.value = true;
        _goldWeightError.value = null;
      }
    } else {
      _goldWeightValid.value = true;
      _goldWeightError.value = null;
    }

    // Gold price validation
    if (isGold) {
      final price = double.tryParse(
        currentPriceController.text.replaceAll(',', ''),
      );
      if (price == null) {
        _goldPriceValid.value = false;
        _goldPriceError.value = 'Current price per gram is required';
      } else if (price <= 0) {
        _goldPriceValid.value = false;
        _goldPriceError.value = 'Price must be greater than 0';
      } else {
        _goldPriceValid.value = true;
        _goldPriceError.value = null;
      }
    } else {
      _goldPriceValid.value = true;
      _goldPriceError.value = null;
    }

    // IBAN validation (only for cards with bank account)
    if (isCard && _hasBankAccount.value) {
      final iban = bankAccountNumberController.text.trim();
      if (iban.isEmpty) {
        _ibanValid.value = false;
        _ibanError.value = 'IBAN is required';
      } else if (!RegExp(r'^[A-Z]{2}[0-9]{2}[A-Z0-9]{10,30}$').hasMatch(iban)) {
        _ibanValid.value = false;
        _ibanError.value = 'Invalid IBAN format';
      } else {
        _ibanValid.value = true;
        _ibanError.value = null;
      }
    } else {
      _ibanValid.value = true;
      _ibanError.value = null;
    }

    // Overall form validity
    bool valid =
        _accountNameValid.value &&
        _currencyValid.value &&
        _balanceValid.value &&
        _cardNumberValid.value &&
        _expiryValidNotifier.value &&
        _creditLimitValid.value &&
        _paymentDueDayValid.value &&
        _walletProviderValid.value &&
        _phoneValid.value &&
        _goldWeightValid.value &&
        _goldPriceValid.value;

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
    if (provider == 'WE Pay') {
      return phone.startsWith('015');
    }
    return true;
  }

  String _getWalletPhoneErrorMessage(String provider) {
    if (provider == 'Vodafone Cash') {
      return 'Vodafone Cash numbers start with 010';
    }
    if (provider == 'Etisalat Cash') {
      return 'Etisalat Cash numbers start with 011';
    }
    if (provider == 'Orange Cash') {
      return 'Orange Cash numbers start with 012';
    }
    if (provider == 'WE Pay') {
      return 'WE Pay numbers start with 012 or 015';
    }
    return 'Invalid phone number';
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
          errorText: _balanceTouched.value ? _balanceError.value : null,
          isValid: _balanceTouched.value ? _balanceValid.value : true,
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
          hintText: '1234 5678 9012 3456',
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(16),
            CardNumberFormatter(),
          ],
          onChanged: (_) {
            setState(() {});
            _updateFormValidity();
          },
          suffixText: _detectedCardBrandLabel,
          errorText: _cardNumberTouched.value ? _cardNumberError.value : null,
          isValid: _cardNumberTouched.value ? _cardNumberValid.value : true,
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
                    errorText: _ibanTouched.value ? _ibanError.value : null,
                    isValid: _ibanTouched.value ? _ibanValid.value : true,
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
            errorText: _creditLimitTouched.value
                ? _creditLimitError.value
                : null,
            isValid: _creditLimitTouched.value ? _creditLimitValid.value : true,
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
            errorText: _paymentDueDayTouched.value
                ? _paymentDueDayError.value
                : null,
            isValid: _paymentDueDayTouched.value
                ? _paymentDueDayValid.value
                : true,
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
          keyboardType: TextInputType.phone,
          errorText: _phoneTouched.value ? _phoneError.value : null,
          isValid: _phoneTouched.value ? _phoneValid.value : true,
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
          errorText: _balanceTouched.value ? _balanceError.value : null,
          isValid: _balanceTouched.value ? _balanceValid.value : true,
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
          errorText: _goldWeightTouched.value ? _goldWeightError.value : null,
          isValid: _goldWeightTouched.value ? _goldWeightValid.value : true,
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
          errorText: _goldPriceTouched.value ? _goldPriceError.value : null,
          isValid: _goldPriceTouched.value ? _goldPriceValid.value : true,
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
          errorText: _goldPriceTouched.value ? _goldPriceError.value : null,
          isValid: _goldPriceTouched.value ? _goldPriceValid.value : true,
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
                      accountNameController.text.isNotEmpty ||
                      balanceController.text.isNotEmpty;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: BoxDecoration(
                      boxShadow: isValid
                          ? [
                              BoxShadow(
                                color: AppColors.primaryAccent.withValues(
                                  alpha: 0.08,
                                ),
                                blurStyle: BlurStyle.normal,
                                blurRadius: 6,
                                spreadRadius: 0,
                              ),
                            ]
                          : hasInput
                          ? [
                              BoxShadow(
                                color: AppColors.danger.withValues(alpha: 0.08),
                                blurStyle: BlurStyle.normal,
                                blurRadius: 6,
                                spreadRadius: 0,
                              ),
                            ]
                          : null,
                    ),
                    child: IconButton(
                      onPressed: isValid ? _saveAccount : null,
                      icon: Icon(
                        PhosphorIconsRegular.check,
                        size: 20,
                        color: !hasInput
                            ? Colors.white
                            : isValid
                            ? AppColors.primaryAccent
                            : AppColors.danger,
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
                    errorTextNotifier: _accountNameError,
                    isValidNotifier: _accountNameValid,
                    touchedNotifier: _accountNameTouched,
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
