import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/buckets/data/models/savings_movement.dart';
import 'package:budget_wise/subscriptions/data/utils/subscription_receipt_key.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';

extension TransactionModelX on TransactionModel {
  bool get isBalanceAdjustment =>
      SystemCategoryIds.isBalanceAdjustment(categoryId);

  bool get isAccountTransfer => SystemCategoryIds.isAccountTransfer(categoryId);

  bool get isSystemTransaction => SystemCategoryIds.isSystem(categoryId);

  bool get isTransferLeg =>
      transferGroupId != null && transferGroupId!.isNotEmpty;

  bool get isInternalTransfer =>
      type == TransactionType.transfer ||
      isTransferLeg ||
      (toAccountId?.isNotEmpty ?? false);

  // Older versions assigned the transfer category to uncategorized entries.
  String get reportingCategoryId =>
      isAccountTransfer && !isInternalTransfer ? '' : categoryId;

  bool get isManagedLedgerRow =>
      id.startsWith(subscriptionReceiptPrefix) ||
      (transferGroupId?.startsWith(SavingsMovement.idPrefix) ?? false);
}
