import 'package:budget_wise/accounts/data/models/account_model.dart';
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
}
