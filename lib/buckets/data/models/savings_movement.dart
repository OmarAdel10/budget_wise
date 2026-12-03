import 'dart:math' as math;

import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:intl/intl.dart';

/// One original deposit, adjustment, or reversal and its two ledger legs.
/// A pending movement can be resumed without regenerating its ID or amounts.
class SavingsMovement {
  static const idPrefix = 'savings-movement:';
  static const _reversalDescription = 'Saving reversal: ';

  static bool isReversalLeg(TransactionModel row) =>
      (row.transferGroupId?.startsWith(idPrefix) ?? false) &&
      (row.description?.startsWith(_reversalDescription) ?? false);
  static const categoryId = 'saving_contribution';

  const SavingsMovement({
    required this.goalId,
    required this.goalName,
    required this.day,
    required this.sequence,
    required this.ownerId,
    required this.currency,
    required this.sourceAccountId,
    required this.savingAccountId,
    required this.previousAmount,
    required this.nextAmount,
    required this.customAmount,
    required this.date,
  });

  final String goalId;
  final String goalName;
  final int day;
  final int sequence;
  final String ownerId;
  final String currency;
  final String sourceAccountId;
  final String savingAccountId;

  /// Funded amounts are kept as exact minor units.
  final int previousAmount;
  final int nextAmount;
  final bool customAmount;
  final DateTime date;

  String get id => '$idPrefix${Uri.encodeComponent(goalId)}:$day:$sequence';
  int get delta => nextAmount - previousAmount;
  String get debitId => delta > 0 ? sourceAccountId : savingAccountId;
  String get creditId => delta > 0 ? savingAccountId : sourceAccountId;
  double get amount => fromMinorUnits(delta.abs(), currency);

  static double fromMinorUnits(int amount, String currency) {
    return amount / _scale(currency);
  }

  static int toMinorUnits(double amount, String currency) {
    final scaled = amount * _scale(currency);
    if (!scaled.isFinite || scaled.isNegative || scaled > 9000000000000) {
      throw const SavingsMovementRejected('invalid_contribution_amount');
    }
    final rounded = scaled.round();
    if ((scaled - rounded).abs() > 0.00001) {
      throw const SavingsMovementRejected('invalid_contribution_precision');
    }
    return rounded;
  }

  static num _scale(String currency) => math.pow(
    10,
    NumberFormat.simpleCurrency(name: currency).decimalDigits ?? 2,
  );

  List<TransactionModel> get legs {
    final action = delta > 0 ? 'Saving contribution: ' : _reversalDescription;
    TransactionModel leg(TransactionType type, String account, String other) {
      return TransactionModel(
        id: '$id:${type.name}',
        userId: ownerId,
        type: type,
        description: '$action$goalName',
        transactionAmount: amount,
        transactionCurrency: currency,
        categoryId: categoryId,
        accountId: account,
        toAccountId: other,
        transferGroupId: id,
        transactionDate: date,
        createdAt: date,
        updatedAt: date,
      );
    }

    return [
      leg(TransactionType.expense, debitId, creditId),
      leg(TransactionType.income, creditId, debitId),
    ];
  }

  Map<String, dynamic> toMap() => {
    'goalId': goalId,
    'goalName': goalName,
    'day': day,
    'sequence': sequence,
    'ownerId': ownerId,
    'currency': currency,
    'sourceAccountId': sourceAccountId,
    'savingAccountId': savingAccountId,
    'previousAmount': previousAmount,
    'nextAmount': nextAmount,
    'customAmount': customAmount,
    'date': date.toIso8601String(),
  };

  factory SavingsMovement.fromMap(Map<String, dynamic> map) => SavingsMovement(
    goalId: map['goalId'] as String,
    goalName: map['goalName'] as String,
    day: map['day'] as int,
    sequence: map['sequence'] as int,
    ownerId: map['ownerId'] as String,
    currency: map['currency'] as String,
    sourceAccountId: map['sourceAccountId'] as String,
    savingAccountId: map['savingAccountId'] as String,
    previousAmount: map['previousAmount'] as int,
    nextAmount: map['nextAmount'] as int,
    customAmount: map['customAmount'] as bool,
    date: DateTime.parse(map['date'] as String),
  );
}

/// A definitive validation failure before balances have been changed.
class SavingsMovementRejected implements Exception {
  const SavingsMovementRejected(this.code);

  final String code;

  @override
  String toString() => code;
}
