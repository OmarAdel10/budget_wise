import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

NumberFormat homeMoney(BuildContext context, String currency) =>
    NumberFormat.currency(
      locale: Localizations.localeOf(context).toString(),
      name: currency,
      symbol: '$currency ',
    );

String homeAccountBalance(BuildContext context, AccountModel account) {
  if (account.accountType != AccountType.gold) {
    return homeMoney(context, account.currency).format(account.balance);
  }
  final weightFormat = NumberFormat.decimalPattern(
    Localizations.localeOf(context).toString(),
  )..maximumFractionDigits = 3;
  return '${weightFormat.format(account.goldWeight)} g';
}
