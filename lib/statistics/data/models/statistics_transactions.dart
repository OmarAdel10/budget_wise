import 'package:budget_wise/subscriptions/data/utils/subscription_receipt_key.dart';
import 'package:budget_wise/transaction/data/models/transaction_extensions.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';

bool isSavingsContribution(TransactionModel transaction) =>
    transaction.categoryId == 'saving_contribution';

bool countsAsCashFlow(TransactionModel transaction) =>
    !transaction.isBalanceAdjustment &&
    !transaction.isInternalTransfer &&
    !isSavingsContribution(transaction);

bool isStatisticsAmount(TransactionModel transaction) =>
    transaction.transactionAmount.isFinite && transaction.transactionAmount > 0;

DateTime statisticsLocalDate(TransactionModel transaction) =>
    transaction.transactionDate.toLocal();

bool isInStatisticsMonth(TransactionModel transaction, DateTime month) {
  final date = statisticsLocalDate(transaction);
  return date.year == month.year && date.month == month.month;
}

String? recordedSubscriptionName(TransactionModel transaction) {
  // Older subscription payments have an exact generated title and localized
  // note but no subscription ID. Require both markers to identify the payment.
  final description = transaction.description;
  const suffix = ' Payment';
  if (description == null || !description.endsWith(suffix)) return null;
  final name = description.substring(0, description.length - suffix.length);
  if (name.isEmpty) return null;
  final notes = transaction.transactionNotes;
  if (notes == null ||
      (!notes.startsWith('$name subscription, renewing on ') &&
          !notes.startsWith('اشتراك $name، تم تجديد في '))) {
    return null;
  }
  return name;
}

String? recordedSubscriptionId(TransactionModel transaction) {
  final parts = transaction.id.split(':');
  if (parts.length != 3 ||
      !transaction.id.startsWith(subscriptionReceiptPrefix) ||
      parts[1].isEmpty ||
      !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(parts[2])) {
    return null;
  }
  try {
    return Uri.decodeComponent(parts[1]);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
}
