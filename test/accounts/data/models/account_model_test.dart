import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/data/models/card_brand.dart';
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
        'bankAccountNumber': '',
        'creditLimit': 0.0,
        'paymentDueDay': 0,
        'cardSubType': 'credit',
        'goldKarat': '21K',
        'goldWeight': 0.0,
        'goldPricePerGram': 0.0,
        'goldPurchasePricePerGram': null,
        'isAtmWithdrawalTarget': false,
        'excludeFromTotals': false,
        'hideFromNetWorth': false,
        'updatePriceAutomatically': false,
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

    group('fromMap defensive', () {
      test('missing fields do not throw and use defaults', () {
        final model = AccountModel.fromMap(<String, dynamic>{
          'accountType': 'cash',
          'accountIconCodePoint': 0xe123,
        });
        expect(model.id, '');
        expect(model.userId, '');
        expect(model.title, '');
        expect(model.currency, '');
        expect(model.initialBalance, 0.0);
        expect(model.balance, 0.0);
        expect(model.isSynced, false);
        expect(model.smsSenderIds, isNull);
        expect(model.createdAt, isNotNull);
        expect(model.updatedAt, isNotNull);
        expect(model.bankAccountNumber, '');
        expect(model.creditLimit, 0.0);
        expect(model.paymentDueDay, 0);
        expect(model.cardSubType, '');
        expect(model.goldKarat, '');
        expect(model.goldWeight, 0.0);
        expect(model.goldPricePerGram, 0.0);
        expect(model.goldPurchasePricePerGram, isNull);
        expect(model.isAtmWithdrawalTarget, false);
        expect(model.excludeFromTotals, false);
        expect(model.hideFromNetWorth, false);
        expect(model.updatePriceAutomatically, false);
      });

      test('int balance and initialBalance are accepted as doubles', () {
        final model = AccountModel.fromMap(
          validMap()
            ..['initialBalance'] = 100
            ..['balance'] = 50,
        );
        expect(model.initialBalance, 100.0);
        expect(model.balance, 50.0);
      });

      test('invalid date strings fall back to now instead of throwing', () {
        final model = AccountModel.fromMap(
          validMap()
            ..['createdAt'] = 'not-a-date'
            ..['updatedAt'] = null,
        );
        expect(model.createdAt, isNotNull);
        expect(model.updatedAt, isNotNull);
      });

      test('wrong types are handled defensively instead of throwing', () {
        final model = AccountModel.fromMap(
          validMap()
            ..['smsSenderIds'] = <dynamic>['a', 1, null, 'b']
            ..['isSynced'] = null,
        );
        expect(model.smsSenderIds, <String>['a', 'b']);
        expect(model.isSynced, false);
      });

      group('guarded required fields', () {
        test('wrong-type id defaults to empty string instead of throwing', () {
          final model = AccountModel.fromMap(validMap()..['id'] = 123);
          expect(model.id, '');
        });

        test(
          'wrong-type userId defaults to empty string instead of throwing',
          () {
            final model = AccountModel.fromMap(validMap()..['userId'] = 123);
            expect(model.userId, '');
          },
        );

        test(
          'wrong-type title defaults to empty string instead of throwing',
          () {
            final model = AccountModel.fromMap(validMap()..['title'] = 123);
            expect(model.title, '');
          },
        );

        test(
          'wrong-type currency defaults to empty string instead of throwing',
          () {
            final model = AccountModel.fromMap(validMap()..['currency'] = 123);
            expect(model.currency, '');
          },
        );

        test(
          'wrong-type initialBalance defaults to 0.0 instead of throwing',
          () {
            final model = AccountModel.fromMap(
              validMap()..['initialBalance'] = 'not-a-number',
            );
            expect(model.initialBalance, 0.0);
          },
        );

        test('wrong-type balance defaults to 0.0 instead of throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['balance'] = 'not-a-number',
          );
          expect(model.balance, 0.0);
        });

        test('int-createdAt falls back to now instead of throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['createdAt'] = 1704067200,
          );
          expect(model.createdAt, isNotNull);
        });

        test('bool-createdAt falls back to now instead of throwing', () {
          final model = AccountModel.fromMap(validMap()..['createdAt'] = true);
          expect(model.createdAt, isNotNull);
        });

        test('int-updatedAt falls back to now instead of throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['updatedAt'] = 1704067200,
          );
          expect(model.updatedAt, isNotNull);
        });

        test('bool-updatedAt falls back to now instead of throwing', () {
          final model = AccountModel.fromMap(validMap()..['updatedAt'] = false);
          expect(model.updatedAt, isNotNull);
        });
      });

      group('accountIcon', () {
        test('missing accountIconCodePoint defaults to 0 without throwing', () {
          final model = AccountModel.fromMap(
            validMap()..remove('accountIconCodePoint'),
          );
          expect(model.accountIcon.codePoint, 0);
        });

        test(
          'wrong-type accountIconCodePoint defaults to 0 without throwing',
          () {
            final model = AccountModel.fromMap(
              validMap()..['accountIconCodePoint'] = 'not-an-int',
            );
            expect(model.accountIcon.codePoint, 0);
          },
        );

        test('wrong-type accountIconFontFamily is null without throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['accountIconFontFamily'] = 123,
          );
          expect(model.accountIcon.fontFamily, isNull);
        });

        test('wrong-type accountIconFontPackage is null without throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['accountIconFontPackage'] = 123,
          );
          expect(model.accountIcon.fontPackage, isNull);
        });
      });

      group('cardBrand', () {
        test('unknown cardBrand yields null instead of throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['cardBrand'] = 'nonexistent-brand',
          );
          expect(model.cardBrand, isNull);
        });

        test('missing cardBrand key yields null', () {
          final map = Map<String, dynamic>.from(validMap())
            ..remove('cardBrand');
          final model = AccountModel.fromMap(map);
          expect(model.cardBrand, isNull);
        });

        test('explicit null cardBrand yields null', () {
          final model = AccountModel.fromMap(validMap()..['cardBrand'] = null);
          expect(model.cardBrand, isNull);
        });

        test('valid cardBrand visa passes through', () {
          final model = AccountModel.fromMap(
            validMap()..['cardBrand'] = 'visa',
          );
          expect(model.cardBrand, CardBrand.visa);
        });

        test('valid cardBrand mastercard passes through', () {
          final model = AccountModel.fromMap(
            validMap()..['cardBrand'] = 'mastercard',
          );
          expect(model.cardBrand, CardBrand.mastercard);
        });
      });

      group('wrong-type nullable strings', () {
        test('card*, phone and wallet wrong-type values become null', () {
          final model = AccountModel.fromMap(
            validMap()
              ..['cardBankName'] = 123
              ..['cardHolderName'] = 123
              ..['cardNumber'] = 123
              ..['cardExpiryDate'] = 123
              ..['phoneNumber'] = 123
              ..['walletProvider'] = 123,
          );
          expect(model.cardBankName, isNull);
          expect(model.cardHolderName, isNull);
          expect(model.cardNumber, isNull);
          expect(model.cardExpiryDate, isNull);
          expect(model.phoneNumber, isNull);
          expect(model.walletProvider, isNull);
        });

        test('wrong-type smsIdentifier becomes null instead of throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['smsIdentifier'] = 123,
          );
          expect(model.smsIdentifier, isNull);
        });
      });

      group('booleans', () {
        test(
          'non-bool isSynced and lowBalanceAlertEnabled default to false',
          () {
            final model = AccountModel.fromMap(
              validMap()
                ..['isSynced'] = 1
                ..['lowBalanceAlertEnabled'] = 'yes',
            );
            expect(model.isSynced, false);
            expect(model.lowBalanceAlertEnabled, false);
          },
        );

        test('null isSynced and lowBalanceAlertEnabled default to false', () {
          final model = AccountModel.fromMap(
            validMap()
              ..['isSynced'] = null
              ..['lowBalanceAlertEnabled'] = null,
          );
          expect(model.isSynced, false);
          expect(model.lowBalanceAlertEnabled, false);
        });
      });

      group('lowBalanceAlertAmount', () {
        test('int input is accepted as double', () {
          final model = AccountModel.fromMap(
            validMap()..['lowBalanceAlertAmount'] = 250,
          );
          expect(model.lowBalanceAlertAmount, 250.0);
        });

        test('wrong-type value defaults to 0.0 without throwing', () {
          final model = AccountModel.fromMap(
            validMap()..['lowBalanceAlertAmount'] = 'not-a-number',
          );
          expect(model.lowBalanceAlertAmount, 0.0);
        });
      });

      group('new account fields', () {
        test('default values for new fields', () {
          final model = AccountModel.fromMap(validMap());
          expect(model.bankAccountNumber, '');
          expect(model.creditLimit, 0.0);
          expect(model.paymentDueDay, 0);
          expect(model.cardSubType, 'credit');
          expect(model.goldKarat, '21K');
          expect(model.goldWeight, 0.0);
          expect(model.goldPricePerGram, 0.0);
          expect(model.goldPurchasePricePerGram, isNull);
          expect(model.isAtmWithdrawalTarget, false);
          expect(model.excludeFromTotals, false);
          expect(model.hideFromNetWorth, false);
          expect(model.updatePriceAutomatically, false);
        });

        test('wrong-type bankAccountNumber becomes empty string', () {
          final model = AccountModel.fromMap(
            validMap()..['bankAccountNumber'] = 123,
          );
          expect(model.bankAccountNumber, '');
        });

        test('wrong-type creditLimit defaults to 0.0', () {
          final model = AccountModel.fromMap(
            validMap()..['creditLimit'] = 'not-a-number',
          );
          expect(model.creditLimit, 0.0);
        });

        test('wrong-type paymentDueDay defaults to 0', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 'not-a-number',
          );
          expect(model.paymentDueDay, 0);
        });

        test('non-finite paymentDueDay (NaN) defaults to 0', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = double.nan,
          );
          expect(model.paymentDueDay, 0);
        });

        test('non-finite paymentDueDay (infinity) defaults to 0', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = double.infinity,
          );
          expect(model.paymentDueDay, 0);
        });

        test('paymentDueDay int value passes through', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 25,
          );
          expect(model.paymentDueDay, 25);
        });

        test('paymentDueDay double rounds down (.4 → .0)', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 25.4,
          );
          expect(model.paymentDueDay, 25);
        });

        test('paymentDueDay double rounds up (.7 → 26)', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 25.7,
          );
          expect(model.paymentDueDay, 26);
        });

        test('paymentDueDay 1 → 1 (lower boundary)', () {
          final model = AccountModel.fromMap(validMap()..['paymentDueDay'] = 1);
          expect(model.paymentDueDay, 1);
        });

        test('paymentDueDay 31 → 31 (upper boundary)', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 31,
          );
          expect(model.paymentDueDay, 31);
        });

        test('paymentDueDay negative clamps to 1', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = -5,
          );
          expect(model.paymentDueDay, 1);
        });

        test('paymentDueDay above 31 clamps to 31', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 100,
          );
          expect(model.paymentDueDay, 31);
        });

        test('paymentDueDay 0 preserved (not clamped to 1)', () {
          final model = AccountModel.fromMap(validMap()..['paymentDueDay'] = 0);
          expect(model.paymentDueDay, 0);
        });

        test('paymentDueDay 0.4 rounds to 0 → preserved', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 0.4,
          );
          expect(model.paymentDueDay, 0);
        });

        test('paymentDueDay 0.6 rounds to 1', () {
          final model = AccountModel.fromMap(
            validMap()..['paymentDueDay'] = 0.6,
          );
          expect(model.paymentDueDay, 1);
        });

        test('missing paymentDueDay key defaults to 0', () {
          final map = Map<String, dynamic>.from(validMap())
            ..remove('paymentDueDay');
          final model = AccountModel.fromMap(map);
          expect(model.paymentDueDay, 0);
        });

        test('wrong-type cardSubType becomes empty string', () {
          final model = AccountModel.fromMap(validMap()..['cardSubType'] = 123);
          expect(model.cardSubType, '');
        });

        test('wrong-type goldKarat becomes empty string', () {
          final model = AccountModel.fromMap(validMap()..['goldKarat'] = 123);
          expect(model.goldKarat, '');
        });

        test('wrong-type goldWeight defaults to 0.0', () {
          final model = AccountModel.fromMap(
            validMap()..['goldWeight'] = 'not-a-number',
          );
          expect(model.goldWeight, 0.0);
        });

        test('wrong-type goldPricePerGram defaults to 0.0', () {
          final model = AccountModel.fromMap(
            validMap()..['goldPricePerGram'] = 'not-a-number',
          );
          expect(model.goldPricePerGram, 0.0);
        });

        test('wrong-type goldPurchasePricePerGram becomes null', () {
          final model = AccountModel.fromMap(
            validMap()..['goldPurchasePricePerGram'] = 'not-a-number',
          );
          expect(model.goldPurchasePricePerGram, isNull);
        });

        test('int creditLimit coerces to double', () {
          final model = AccountModel.fromMap(
            validMap()..['creditLimit'] = 50000,
          );
          expect(model.creditLimit, 50000.0);
        });

        test('int goldWeight coerces to double', () {
          final model = AccountModel.fromMap(validMap()..['goldWeight'] = 155);
          expect(model.goldWeight, 155.0);
        });

        test('int goldPricePerGram coerces to double', () {
          final model = AccountModel.fromMap(
            validMap()..['goldPricePerGram'] = 80,
          );
          expect(model.goldPricePerGram, 80.0);
        });

        test('int goldPurchasePricePerGram coerces to double', () {
          final model = AccountModel.fromMap(
            validMap()..['goldPurchasePricePerGram'] = 70,
          );
          expect(model.goldPurchasePricePerGram, 70.0);
        });

        test('non-bool isAtmWithdrawalTarget defaults to false', () {
          final model = AccountModel.fromMap(
            validMap()..['isAtmWithdrawalTarget'] = 'yes',
          );
          expect(model.isAtmWithdrawalTarget, false);
        });

        test('non-bool excludeFromTotals defaults to false', () {
          final model = AccountModel.fromMap(
            validMap()..['excludeFromTotals'] = 1,
          );
          expect(model.excludeFromTotals, false);
        });

        test('non-bool hideFromNetWorth defaults to false', () {
          final model = AccountModel.fromMap(
            validMap()..['hideFromNetWorth'] = null,
          );
          expect(model.hideFromNetWorth, false);
        });

        test('non-bool updatePriceAutomatically defaults to false', () {
          final model = AccountModel.fromMap(
            validMap()..['updatePriceAutomatically'] = 'on',
          );
          expect(model.updatePriceAutomatically, false);
        });
      });
    });
  });

  group('copyWith', () {
    late AccountModel original;

    setUp(() {
      original = AccountModel(
        id: 'id1',
        userId: 'user1',
        accountType: AccountType.bank,
        title: 'My Account',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 1000.0,
        balance: 750.5,
        currency: 'EGP',
        cardBankName: 'Bank',
        cardHolderName: 'Holder',
        cardNumber: '12345678',
        cardExpiryDate: '12/28',
        cardBrand: CardBrand.visa,
        phoneNumber: '+201000000000',
        walletProvider: 'Wallet',
        createdAt: DateTime(2024, 1, 1, 12, 30, 0),
        updatedAt: DateTime(2024, 1, 2, 9, 15, 0),
        isSynced: true,
        lowBalanceAlertEnabled: true,
        smsSenderIds: <String>['id1', 'id2'],
        smsIdentifier: 'sms-1',
        lowBalanceAlertAmount: 100.0,
        bankAccountNumber: '1234567890',
        creditLimit: 50000.0,
        paymentDueDay: 25,
        cardSubType: 'credit',
        goldKarat: '21K',
        goldWeight: 155.6,
        goldPricePerGram: 80.0,
        goldPurchasePricePerGram: 70.0,
        isAtmWithdrawalTarget: true,
        excludeFromTotals: false,
        hideFromNetWorth: false,
        updatePriceAutomatically: true,
      );
    });

    test('no arguments returns a model with the same values', () {
      final copy = original.copyWith();
      expect(copy.id, original.id);
      expect(copy.userId, original.userId);
      expect(copy.accountType, original.accountType);
      expect(copy.title, original.title);
      expect(copy.accountIcon.codePoint, original.accountIcon.codePoint);
      expect(copy.accountIcon.fontFamily, original.accountIcon.fontFamily);
      expect(copy.initialBalance, original.initialBalance);
      expect(copy.balance, original.balance);
      expect(copy.currency, original.currency);
      expect(copy.cardBankName, original.cardBankName);
      expect(copy.cardHolderName, original.cardHolderName);
      expect(copy.cardNumber, original.cardNumber);
      expect(copy.cardExpiryDate, original.cardExpiryDate);
      expect(copy.cardBrand, original.cardBrand);
      expect(copy.phoneNumber, original.phoneNumber);
      expect(copy.walletProvider, original.walletProvider);
      expect(copy.createdAt, original.createdAt);
      expect(copy.updatedAt, original.updatedAt);
      expect(copy.isSynced, original.isSynced);
      expect(copy.lowBalanceAlertEnabled, original.lowBalanceAlertEnabled);
      expect(copy.smsSenderIds, original.smsSenderIds);
      expect(copy.smsIdentifier, original.smsIdentifier);
      expect(copy.lowBalanceAlertAmount, original.lowBalanceAlertAmount);
      expect(copy.bankAccountNumber, original.bankAccountNumber);
      expect(copy.creditLimit, original.creditLimit);
      expect(copy.paymentDueDay, original.paymentDueDay);
      expect(copy.cardSubType, original.cardSubType);
      expect(copy.goldKarat, original.goldKarat);
      expect(copy.goldWeight, original.goldWeight);
      expect(copy.goldPricePerGram, original.goldPricePerGram);
      expect(copy.goldPurchasePricePerGram, original.goldPurchasePricePerGram);
      expect(copy.isAtmWithdrawalTarget, original.isAtmWithdrawalTarget);
      expect(copy.excludeFromTotals, original.excludeFromTotals);
      expect(copy.hideFromNetWorth, original.hideFromNetWorth);
      expect(copy.updatePriceAutomatically, original.updatePriceAutomatically);
    });

    test('updates only the provided fields', () {
      final copy = original.copyWith(
        id: 'id2',
        userId: 'user2',
        accountType: AccountType.gold,
        title: 'New Title',
        accountIcon: const IconData(0xe900, fontFamily: 'MaterialIcons'),
        initialBalance: 200.0,
        balance: 150.0,
        currency: 'USD',
        cardBankName: 'New Bank',
        cardHolderName: 'New Holder',
        cardNumber: '8765',
        cardExpiryDate: '01/30',
        cardBrand: CardBrand.mezza,
        phoneNumber: '+201111111111',
        walletProvider: 'New Wallet',
        createdAt: DateTime(2023, 6, 6),
        updatedAt: DateTime(2023, 6, 7),
        isSynced: false,
        lowBalanceAlertEnabled: false,
        smsSenderIds: <String>['x'],
        smsIdentifier: 'sms-2',
        lowBalanceAlertAmount: 50.0,
        bankAccountNumber: '0987654321',
        creditLimit: 75000.0,
        paymentDueDay: 15,
        cardSubType: 'prepaid',
        goldKarat: '18K',
        goldWeight: 200.0,
        goldPricePerGram: 90.0,
        goldPurchasePricePerGram: 80.0,
        isAtmWithdrawalTarget: false,
        excludeFromTotals: true,
        hideFromNetWorth: true,
        updatePriceAutomatically: false,
      );

      expect(copy.id, 'id2');
      expect(copy.userId, 'user2');
      expect(copy.accountType, AccountType.gold);
      expect(copy.title, 'New Title');
      expect(copy.accountIcon.codePoint, 0xe900);
      expect(copy.accountIcon.fontFamily, 'MaterialIcons');
      expect(copy.initialBalance, 200.0);
      expect(copy.balance, 150.0);
      expect(copy.currency, 'USD');
      expect(copy.cardBankName, 'New Bank');
      expect(copy.cardHolderName, 'New Holder');
      expect(copy.cardNumber, '8765');
      expect(copy.cardExpiryDate, '01/30');
      expect(copy.cardBrand, CardBrand.mezza);
      expect(copy.phoneNumber, '+201111111111');
      expect(copy.walletProvider, 'New Wallet');
      expect(copy.createdAt, DateTime(2023, 6, 6));
      expect(copy.updatedAt, DateTime(2023, 6, 7));
      expect(copy.isSynced, false);
      expect(copy.lowBalanceAlertEnabled, false);
      expect(copy.smsSenderIds, <String>['x']);
      expect(copy.smsIdentifier, 'sms-2');
      expect(copy.lowBalanceAlertAmount, 50.0);
      expect(copy.bankAccountNumber, '0987654321');
      expect(copy.creditLimit, 75000.0);
      expect(copy.paymentDueDay, 15);
      expect(copy.cardSubType, 'prepaid');
      expect(copy.goldKarat, '18K');
      expect(copy.goldWeight, 200.0);
      expect(copy.goldPricePerGram, 90.0);
      expect(copy.goldPurchasePricePerGram, 80.0);
      expect(copy.isAtmWithdrawalTarget, false);
      expect(copy.excludeFromTotals, true);
      expect(copy.hideFromNetWorth, true);
      expect(copy.updatePriceAutomatically, false);
    });

    test('explicit null arguments keep the original values', () {
      final copy = original.copyWith(
        id: null,
        title: null,
        cardBrand: null,
        goldPurchasePricePerGram: null,
        isSynced: null,
        lowBalanceAlertAmount: null,
      );
      expect(copy.id, original.id);
      expect(copy.title, original.title);
      expect(copy.cardBrand, original.cardBrand);
      expect(copy.goldPurchasePricePerGram, original.goldPurchasePricePerGram);
      expect(copy.isSynced, original.isSynced);
      expect(copy.lowBalanceAlertAmount, original.lowBalanceAlertAmount);
    });
  });

  group('AccountModel.empty', () {
    test('returns a model with all default values', () {
      final model = AccountModel.empty();
      expect(model.id, '');
      expect(model.userId, '');
      expect(model.accountType, AccountType.cash);
      expect(model.title, '');
      expect(model.accountIcon.codePoint, Icons.account_balance.codePoint);
      expect(model.initialBalance, 0.0);
      expect(model.balance, 0.0);
      expect(model.currency, '');
      expect(model.cardBankName, '');
      expect(model.cardHolderName, '');
      expect(model.cardNumber, '');
      expect(model.cardExpiryDate, '');
      expect(model.cardBrand, isNull);
      expect(model.phoneNumber, isNull);
      expect(model.walletProvider, isNull);
      expect(model.createdAt, isNotNull);
      expect(model.updatedAt, isNotNull);
      expect(model.isSynced, false);
      expect(model.lowBalanceAlertEnabled, false);
      expect(model.smsSenderIds, isNull);
      expect(model.smsIdentifier, isNull);
      expect(model.lowBalanceAlertAmount, 0.0);
      expect(model.bankAccountNumber, '');
      expect(model.creditLimit, 0.0);
      expect(model.paymentDueDay, 0);
      expect(model.cardSubType, '');
      expect(model.goldKarat, '');
      expect(model.goldWeight, 0.0);
      expect(model.goldPricePerGram, 0.0);
      expect(model.goldPurchasePricePerGram, isNull);
      expect(model.isAtmWithdrawalTarget, false);
      expect(model.excludeFromTotals, false);
      expect(model.hideFromNetWorth, false);
      expect(model.updatePriceAutomatically, false);
    });
  });

  group('toMap/fromJson round-trip', () {
    test('full round-trip preserves all fields', () {
      final original = AccountModel(
        id: 'id1',
        userId: 'user1',
        accountType: AccountType.bank,
        title: 'My Account',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 1000.0,
        balance: 750.5,
        currency: 'EGP',
        cardBankName: 'Bank',
        cardHolderName: 'Holder',
        cardNumber: '12345678',
        cardExpiryDate: '12/28',
        cardBrand: CardBrand.visa,
        phoneNumber: '+201000000000',
        walletProvider: 'Wallet',
        createdAt: DateTime(2024, 1, 1, 12, 30, 0),
        updatedAt: DateTime(2024, 1, 2, 9, 15, 0),
        isSynced: true,
        lowBalanceAlertEnabled: true,
        smsSenderIds: <String>['id1', 'id2'],
        smsIdentifier: 'sms-1',
        lowBalanceAlertAmount: 100.0,
      );

      final roundTripped = AccountModel.fromJson(original.toJson());

      expect(roundTripped.id, original.id);
      expect(roundTripped.userId, original.userId);
      expect(roundTripped.accountType, original.accountType);
      expect(roundTripped.title, original.title);
      expect(
        roundTripped.accountIcon.codePoint,
        original.accountIcon.codePoint,
      );
      expect(
        roundTripped.accountIcon.fontFamily,
        original.accountIcon.fontFamily,
      );
      expect(
        roundTripped.accountIcon.fontPackage,
        original.accountIcon.fontPackage,
      );
      expect(roundTripped.initialBalance, original.initialBalance);
      expect(roundTripped.balance, original.balance);
      expect(roundTripped.currency, original.currency);
      expect(roundTripped.cardBankName, original.cardBankName);
      expect(roundTripped.cardHolderName, original.cardHolderName);
      expect(roundTripped.cardNumber, original.cardNumber);
      expect(roundTripped.cardExpiryDate, original.cardExpiryDate);
      expect(roundTripped.cardBrand, original.cardBrand);
      expect(roundTripped.phoneNumber, original.phoneNumber);
      expect(roundTripped.walletProvider, original.walletProvider);
      expect(roundTripped.createdAt, original.createdAt);
      expect(roundTripped.updatedAt, original.updatedAt);
      expect(roundTripped.isSynced, original.isSynced);
      expect(
        roundTripped.lowBalanceAlertEnabled,
        original.lowBalanceAlertEnabled,
      );
      expect(roundTripped.smsSenderIds, original.smsSenderIds);
      expect(roundTripped.smsIdentifier, original.smsIdentifier);
      expect(
        roundTripped.lowBalanceAlertAmount,
        original.lowBalanceAlertAmount,
      );
    });

    test('new fields round-trip preserves all values', () {
      final original = AccountModel(
        id: 'id1',
        userId: 'user1',
        accountType: AccountType.bank,
        title: 'My Bank Account',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 1000.0,
        balance: 750.5,
        currency: 'EGP',
        bankAccountNumber: '1234567890',
        creditLimit: 50000.0,
        paymentDueDay: 25,
        cardSubType: 'credit',
        goldKarat: '21K',
        goldWeight: 155.6,
        goldPricePerGram: 80.0,
        goldPurchasePricePerGram: 70.0,
        isAtmWithdrawalTarget: true,
        excludeFromTotals: false,
        hideFromNetWorth: false,
        updatePriceAutomatically: true,
        createdAt: DateTime(2024, 1, 1, 12, 30, 0),
        updatedAt: DateTime(2024, 1, 2, 9, 15, 0),
      );

      final roundTripped = AccountModel.fromJson(original.toJson());

      expect(roundTripped.bankAccountNumber, original.bankAccountNumber);
      expect(roundTripped.creditLimit, original.creditLimit);
      expect(roundTripped.paymentDueDay, original.paymentDueDay);
      expect(roundTripped.cardSubType, original.cardSubType);
      expect(roundTripped.goldKarat, original.goldKarat);
      expect(roundTripped.goldWeight, original.goldWeight);
      expect(roundTripped.goldPricePerGram, original.goldPricePerGram);
      expect(
        roundTripped.goldPurchasePricePerGram,
        original.goldPurchasePricePerGram,
      );
      expect(
        roundTripped.isAtmWithdrawalTarget,
        original.isAtmWithdrawalTarget,
      );
      expect(roundTripped.excludeFromTotals, original.excludeFromTotals);
      expect(roundTripped.hideFromNetWorth, original.hideFromNetWorth);
      expect(
        roundTripped.updatePriceAutomatically,
        original.updatePriceAutomatically,
      );
    });

    test('toMap direct key assertions for new fields', () {
      final original = AccountModel(
        id: 'id1',
        userId: 'user1',
        accountType: AccountType.bank,
        title: 'My Bank Account',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 1000.0,
        balance: 750.5,
        currency: 'EGP',
        bankAccountNumber: '1234567890',
        creditLimit: 50000.0,
        paymentDueDay: 25,
        cardSubType: 'credit',
        goldKarat: '21K',
        goldWeight: 155.6,
        goldPricePerGram: 80.0,
        goldPurchasePricePerGram: 70.0,
        isAtmWithdrawalTarget: true,
        excludeFromTotals: false,
        hideFromNetWorth: false,
        updatePriceAutomatically: true,
        createdAt: DateTime(2024, 1, 1, 12, 30, 0),
        updatedAt: DateTime(2024, 1, 2, 9, 15, 0),
      );

      final map = original.toMap();
      expect(map['bankAccountNumber'], '1234567890');
      expect(map['creditLimit'], 50000.0);
      expect(map['paymentDueDay'], 25);
      expect(map['cardSubType'], 'credit');
      expect(map['goldKarat'], '21K');
      expect(map['goldWeight'], 155.6);
      expect(map['goldPricePerGram'], 80.0);
      expect(map['goldPurchasePricePerGram'], 70.0);
      expect(map['isAtmWithdrawalTarget'], true);
      expect(map['excludeFromTotals'], false);
      expect(map['hideFromNetWorth'], false);
      expect(map['updatePriceAutomatically'], true);
    });

    test('toMap new fields default values when unset', () {
      final original = AccountModel(
        id: 'id1',
        userId: 'user1',
        accountType: AccountType.cash,
        title: 'Cash Account',
        accountIcon: const IconData(0xe123, fontFamily: 'MaterialIcons'),
        initialBalance: 0.0,
        balance: 0.0,
        currency: 'EGP',
        createdAt: DateTime(2024, 1, 1, 12, 30, 0),
        updatedAt: DateTime(2024, 1, 2, 9, 15, 0),
      );

      final map = original.toMap();
      expect(map['bankAccountNumber'], '');
      expect(map['creditLimit'], 0.0);
      expect(map['paymentDueDay'], 0);
      expect(map['cardSubType'], '');
      expect(map['goldKarat'], '');
      expect(map['goldWeight'], 0.0);
      expect(map['goldPricePerGram'], 0.0);
      expect(map['goldPurchasePricePerGram'], isNull);
      expect(map['isAtmWithdrawalTarget'], false);
      expect(map['excludeFromTotals'], false);
      expect(map['hideFromNetWorth'], false);
      expect(map['updatePriceAutomatically'], false);
    });

    test('toMap then fromMap round-trip preserves all fields', () {
      final original = AccountModel(
        id: 'id1',
        userId: 'user1',
        accountType: AccountType.gold,
        title: 'Gold Account',
        accountIcon: const IconData(0xe900, fontPackage: 'CustomPackage'),
        initialBalance: 50.0,
        balance: 25.0,
        currency: 'USD',
        cardBrand: CardBrand.mezza,
        smsSenderIds: <String>['a', 'b'],
        lowBalanceAlertAmount: 10.0,
        createdAt: DateTime(2024, 1, 1),
        updatedAt: DateTime(2024, 1, 2),
      );

      final roundTripped = AccountModel.fromMap(original.toMap());

      expect(roundTripped.accountType, AccountType.gold);
      expect(roundTripped.title, 'Gold Account');
      expect(roundTripped.accountIcon.codePoint, 0xe900);
      expect(roundTripped.accountIcon.fontPackage, 'CustomPackage');
      expect(roundTripped.cardBrand, CardBrand.mezza);
      expect(roundTripped.smsSenderIds, <String>['a', 'b']);
      expect(roundTripped.lowBalanceAlertAmount, 10.0);
    });
  });

  group('fromJson defensive', () {
    test('non-Map JSON array does not throw and returns empty model', () {
      final model = AccountModel.fromJson('[1, 2, 3]');
      expect(model.id, '');
      expect(model.userId, '');
      expect(model.title, '');
      expect(model.currency, '');
    });

    test('non-Map JSON string does not throw and returns empty model', () {
      final model = AccountModel.fromJson('"hello"');
      expect(model.id, '');
      expect(model.userId, '');
      expect(model.title, '');
      expect(model.currency, '');
    });

    test('non-Map JSON number does not throw and returns empty model', () {
      final model = AccountModel.fromJson('42');
      expect(model.id, '');
      expect(model.userId, '');
      expect(model.title, '');
      expect(model.currency, '');
    });
  });
}
