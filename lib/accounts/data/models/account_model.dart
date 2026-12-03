// ignore_for_file: public_member_api_docs, sort_constructors_first, non_const_argument_for_const_parameter
import 'dart:convert';

import 'package:budget_wise/accounts/data/models/card_brand.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

enum AccountType { cash, card, saving, wallet, gold }

class AccountModel {
  final String id;
  final String userId;
  final AccountType accountType;
  final String title;
  final IconData accountIcon;
  final double initialBalance;
  final double balance;
  final String currency;
  final String? cardBankName;
  final String? cardHolderName;
  final String? cardNumber;
  final String? cardExpiryDate;
  final CardBrand? cardBrand;
  final String? phoneNumber;
  final String? walletProvider;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool isSynced;
  final bool isDefault;
  final bool lowBalanceAlertEnabled;
  final List<String>? smsSenderIds;
  final String? smsIdentifier;
  final double lowBalanceAlertAmount;
  final String bankAccountNumber;
  final double creditLimit;
  final int paymentDueDay;
  final String cardSubType;
  final String goldKarat;
  final double goldWeight;
  final double goldPricePerGram;
  final double? goldPurchasePricePerGram;
  final bool isAtmWithdrawalTarget;
  final bool excludeFromTotals;
  final bool hideFromNetWorth;
  final bool updatePriceAutomatically;
  final bool isInstaPay;

  AccountModel({
    this.id = '',
    this.userId = '',
    required this.accountType,
    required this.title,
    required this.accountIcon,
    required this.initialBalance,
    required this.balance,
    required this.currency,
    this.cardBankName = '',
    this.cardHolderName = '',
    this.cardNumber = '',
    this.cardExpiryDate = '',
    this.cardBrand,
    this.phoneNumber,
    this.walletProvider,
    required this.createdAt,
    required this.updatedAt,
    this.isSynced = false,
    this.isDefault = false,
    this.lowBalanceAlertEnabled = false,
    this.smsSenderIds,
    this.smsIdentifier,
    this.lowBalanceAlertAmount = 0.0,
    this.bankAccountNumber = '',
    this.creditLimit = 0.0,
    this.paymentDueDay = 0,
    this.cardSubType = '',
    this.goldKarat = '',
    this.goldWeight = 0.0,
    this.goldPricePerGram = 0.0,
    this.goldPurchasePricePerGram,
    this.isAtmWithdrawalTarget = false,
    this.excludeFromTotals = false,
    this.hideFromNetWorth = false,
    this.updatePriceAutomatically = false,
    this.isInstaPay = false,
  });

  AccountModel copyWith({
    String? id,
    String? userId,
    AccountType? accountType,
    String? title,
    IconData? accountIcon,
    double? initialBalance,
    double? balance,
    String? currency,
    String? cardBankName,
    String? cardHolderName,
    String? cardNumber,
    String? cardExpiryDate,
    CardBrand? cardBrand,
    String? phoneNumber,
    String? walletProvider,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? isSynced,
    bool? isDefault,
    bool? lowBalanceAlertEnabled,
    List<String>? smsSenderIds,
    String? smsIdentifier,
    double? lowBalanceAlertAmount,
    String? bankAccountNumber,
    double? creditLimit,
    int? paymentDueDay,
    String? cardSubType,
    String? goldKarat,
    double? goldWeight,
    double? goldPricePerGram,
    double? goldPurchasePricePerGram,
    bool? isAtmWithdrawalTarget,
    bool? excludeFromTotals,
    bool? hideFromNetWorth,
    bool? updatePriceAutomatically,
    bool? isInstaPay,
  }) {
    return AccountModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      accountType: accountType ?? this.accountType,
      title: title ?? this.title,
      accountIcon: accountIcon ?? this.accountIcon,
      initialBalance: initialBalance ?? this.initialBalance,
      balance: balance ?? this.balance,
      currency: currency ?? this.currency,
      cardBankName: cardBankName ?? this.cardBankName,
      cardHolderName: cardHolderName ?? this.cardHolderName,
      cardNumber: cardNumber ?? this.cardNumber,
      cardExpiryDate: cardExpiryDate ?? this.cardExpiryDate,
      cardBrand: cardBrand ?? this.cardBrand,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      walletProvider: walletProvider ?? this.walletProvider,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isSynced: isSynced ?? this.isSynced,
      isDefault: isDefault ?? this.isDefault,
      lowBalanceAlertEnabled:
          lowBalanceAlertEnabled ?? this.lowBalanceAlertEnabled,
      smsSenderIds: smsSenderIds ?? this.smsSenderIds,
      smsIdentifier: smsIdentifier ?? this.smsIdentifier,
      lowBalanceAlertAmount:
          lowBalanceAlertAmount ?? this.lowBalanceAlertAmount,
      bankAccountNumber: bankAccountNumber ?? this.bankAccountNumber,
      creditLimit: creditLimit ?? this.creditLimit,
      paymentDueDay: paymentDueDay ?? this.paymentDueDay,
      cardSubType: cardSubType ?? this.cardSubType,
      goldKarat: goldKarat ?? this.goldKarat,
      goldWeight: goldWeight ?? this.goldWeight,
      goldPricePerGram: goldPricePerGram ?? this.goldPricePerGram,
      goldPurchasePricePerGram:
          goldPurchasePricePerGram ?? this.goldPurchasePricePerGram,
      isAtmWithdrawalTarget:
          isAtmWithdrawalTarget ?? this.isAtmWithdrawalTarget,
      excludeFromTotals: excludeFromTotals ?? this.excludeFromTotals,
      hideFromNetWorth: hideFromNetWorth ?? this.hideFromNetWorth,
      updatePriceAutomatically:
          updatePriceAutomatically ?? this.updatePriceAutomatically,
      isInstaPay: isInstaPay ?? this.isInstaPay,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'userId': userId,
      'accountType': accountType.name,
      'title': title,
      'accountIconCodePoint': accountIcon.codePoint,
      'accountIconFontFamily': accountIcon.fontFamily,
      'accountIconFontPackage': accountIcon.fontPackage,
      'initialBalance': initialBalance,
      'balance': balance,
      'currency': currency,
      'cardBankName': cardBankName,
      'cardHolderName': cardHolderName,
      'cardNumber': cardNumber,
      'cardExpiryDate': cardExpiryDate,
      'cardBrand': cardBrand?.name,
      'phoneNumber': phoneNumber,
      'walletProvider': walletProvider,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'isSynced': isSynced,
      'isDefault': isDefault,
      'lowBalanceAlertEnabled': lowBalanceAlertEnabled,
      'smsSenderIds': smsSenderIds,
      'smsIdentifier': smsIdentifier,
      'lowBalanceAlertAmount': lowBalanceAlertAmount,
      'bankAccountNumber': bankAccountNumber,
      'creditLimit': creditLimit,
      'paymentDueDay': paymentDueDay,
      'cardSubType': cardSubType,
      'goldKarat': goldKarat,
      'goldWeight': goldWeight,
      'goldPricePerGram': goldPricePerGram,
      'goldPurchasePricePerGram': goldPurchasePricePerGram,
      'isAtmWithdrawalTarget': isAtmWithdrawalTarget,
      'excludeFromTotals': excludeFromTotals,
      'hideFromNetWorth': hideFromNetWorth,
      'updatePriceAutomatically': updatePriceAutomatically,
      'isInstaPay': isInstaPay,
    };
  }

  factory AccountModel.fromMap(Map<String, dynamic> map) {
    return AccountModel(
      id: map['id'] is String && map['id'].isNotEmpty ? map['id'] : Uuid().v4(),
      // Empty is the existing guest owner. Keep it stable across restarts.
      userId: map['userId'] is String ? map['userId'] : Uuid().v4(),
      accountType: AccountType.values.firstWhere(
        (e) => e.name == map['accountType'],
        orElse: () => AccountType.cash,
      ),
      title: map['title'] is String ? map['title'] : '',
      accountIcon: IconData(
        map['accountIconCodePoint'] is int
            ? map['accountIconCodePoint'] as int
            : 0,
        fontFamily: map['accountIconFontFamily'] is String
            ? map['accountIconFontFamily'] as String
            : null,
        fontPackage: map['accountIconFontPackage'] is String
            ? map['accountIconFontPackage'] as String
            : null,
      ),
      initialBalance: map['initialBalance'] is num
          ? map['initialBalance'].toDouble()
          : 0.0,
      balance: map['balance'] is num ? map['balance'].toDouble() : 0.0,
      currency: map['currency'] is String ? map['currency'] : '',
      cardBankName: map['cardBankName'] is String ? map['cardBankName'] : null,
      cardHolderName: map['cardHolderName'] is String
          ? map['cardHolderName']
          : null,
      cardNumber: map['cardNumber'] is String ? map['cardNumber'] : null,
      cardExpiryDate: map['cardExpiryDate'] is String
          ? map['cardExpiryDate']
          : null,
      cardBrand: map['cardBrand'] is String
          ? CardBrand.values
                .where((e) => e.name == map['cardBrand'])
                .firstOrNull
          : null,
      phoneNumber: map['phoneNumber'] is String ? map['phoneNumber'] : null,
      walletProvider: map['walletProvider'] is String
          ? map['walletProvider']
          : null,
      createdAt: map['createdAt'] is Timestamp
          ? (map['createdAt'] as Timestamp).toDate()
          : map['createdAt'] is String
          ? DateTime.tryParse(map['createdAt']) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updatedAt'] is Timestamp
          ? (map['updatedAt'] as Timestamp).toDate()
          : map['updatedAt'] is String
          ? DateTime.tryParse(map['updatedAt']) ?? DateTime.now()
          : DateTime.now(),
      isSynced: map['isSynced'] is bool ? map['isSynced'] : false,
      isDefault: map['isDefault'] as bool? ?? false,
      lowBalanceAlertEnabled: map['lowBalanceAlertEnabled'] is bool
          ? map['lowBalanceAlertEnabled']
          : false,
      smsSenderIds: (map['smsSenderIds'] is List<dynamic>)
          ? (map['smsSenderIds'] as List<dynamic>).whereType<String>().toList()
          : null,
      smsIdentifier: map['smsIdentifier'] is String
          ? map['smsIdentifier']
          : null,
      lowBalanceAlertAmount: map['lowBalanceAlertAmount'] is num
          ? (map['lowBalanceAlertAmount'] as num).toDouble()
          : 0.0,
      bankAccountNumber: map['bankAccountNumber'] is String
          ? map['bankAccountNumber']
          : '',
      creditLimit: map['creditLimit'] is num
          ? map['creditLimit'].toDouble()
          : 0.0,
      paymentDueDay:
          map['paymentDueDay'] is num && (map['paymentDueDay'] as num).isFinite
          ? (() {
              final day = (map['paymentDueDay'] as num).round();
              return day == 0 ? 0 : day.clamp(1, 31);
            })()
          : 0,
      cardSubType: map['cardSubType'] is String ? map['cardSubType'] : '',
      goldKarat: map['goldKarat'] is String ? map['goldKarat'] : '',
      goldWeight: map['goldWeight'] is num ? map['goldWeight'].toDouble() : 0.0,
      goldPricePerGram: map['goldPricePerGram'] is num
          ? map['goldPricePerGram'].toDouble()
          : 0.0,
      goldPurchasePricePerGram: map['goldPurchasePricePerGram'] is num
          ? map['goldPurchasePricePerGram'].toDouble()
          : null,
      isAtmWithdrawalTarget: map['isAtmWithdrawalTarget'] is bool
          ? map['isAtmWithdrawalTarget']
          : false,
      excludeFromTotals: map['excludeFromTotals'] is bool
          ? map['excludeFromTotals']
          : false,
      hideFromNetWorth: map['hideFromNetWorth'] is bool
          ? map['hideFromNetWorth']
          : false,
      updatePriceAutomatically: map['updatePriceAutomatically'] is bool
          ? map['updatePriceAutomatically']
          : false,
      isInstaPay: map['isInstaPay'] is bool ? map['isInstaPay'] : false,
    );
  }

  String toJson() => json.encode(toMap());

  factory AccountModel.fromJson(String source) {
    dynamic decoded;
    try {
      decoded = json.decode(source);
    } on FormatException {
      return AccountModel.empty();
    }
    if (decoded is Map<String, dynamic>) {
      return AccountModel.fromMap(decoded);
    }
    return AccountModel.empty();
  }

  factory AccountModel.empty() => AccountModel(
    id: '',
    accountType: AccountType.cash,
    title: '',
    accountIcon: Icons.account_balance,
    initialBalance: 0.0,
    balance: 0.0,
    currency: '',
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
    isDefault: false,
  );
}
