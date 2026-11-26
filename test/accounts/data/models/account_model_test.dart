import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountType', () {
    test(
      'contains all account types: cash, card, saving, wallet, bank, gold',
      () {
        expect(
          AccountType.values,
          unorderedEquals(<AccountType>[
            AccountType.cash,
            AccountType.card,
            AccountType.saving,
            AccountType.wallet,
            AccountType.bank,
            AccountType.gold,
          ]),
        );
      },
    );
  });

  group('AccountModel serialization', () {
    Map<String, dynamic> validMap({String accountType = 'cash'}) {
      return <String, dynamic>{
        'id': 'id1',
        'userId': 'user1',
        'accountType': accountType,
        'title': 'My Account',
        'accountIconCodePoint': 0xe123,
        'accountIconFontFamily': 'MaterialIcons',
        'accountIconFontPackage': null,
        'initialBalance': 100.0,
        'balance': 100.0,
        'currency': 'EGP',
        'cardBankName': null,
        'cardHolderName': null,
        'cardNumber': null,
        'cardExpiryDate': null,
        'cardBrand': null,
        'phoneNumber': null,
        'walletProvider': null,
        'createdAt': '2024-01-01T00:00:00.000Z',
        'updatedAt': '2024-01-02T00:00:00.000Z',
        'isSynced': false,
        'lowBalanceAlertEnabled': false,
        'smsSenderIds': <String>[],
        'smsIdentifier': null,
        'lowBalanceAlertAmount': 0.0,
      };
    }

    test('fromMap parses accountType bank', () {
      final model = AccountModel.fromMap(validMap(accountType: 'bank'));
      expect(model.accountType, AccountType.bank);
    });

    test('fromMap parses accountType gold', () {
      final model = AccountModel.fromMap(validMap(accountType: 'gold'));
      expect(model.accountType, AccountType.gold);
    });

    test('toMap round-trips accountType bank', () {
      final model = AccountModel(
        accountType: AccountType.bank,
        title: 'My Bank',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 100.0,
        balance: 100.0,
        currency: 'EGP',
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 2),
      );
      expect(model.toMap()['accountType'], 'bank');
    });

    test('toMap round-trips accountType gold', () {
      final model = AccountModel(
        accountType: AccountType.gold,
        title: 'My Gold',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 50.0,
        balance: 50.0,
        currency: 'EGP',
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 2),
      );
      expect(model.toMap()['accountType'], 'gold');
    });

    test('toJson/fromJson round-trip preserves bank and gold', () {
      for (final type in <AccountType>[AccountType.bank, AccountType.gold]) {
        final model = AccountModel(
          accountType: type,
          title: 'Account',
          accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
          initialBalance: 10.0,
          balance: 10.0,
          currency: 'EGP',
          createdAt: DateTime(2024, 1, 1),
          updatedAt: DateTime(2024, 1, 2),
        );
        final roundTripped = AccountModel.fromJson(model.toJson());
        expect(roundTripped.accountType, type);
      }
    });

    test('unknown accountType falls back to cash instead of throwing', () {
      final model = AccountModel.fromMap(validMap(accountType: 'unknown'));
      expect(model.accountType, AccountType.cash);
    });
  });
}
