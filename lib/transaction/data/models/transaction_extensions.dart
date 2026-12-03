import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/buckets/data/models/savings_movement.dart';
import 'package:budget_wise/subscriptions/data/utils/billing_utils.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';

extension TransactionModelX on TransactionModel {
  bool get isBalanceAdjustment =>
      SystemCategoryIds.isBalanceAdjustment(categoryId);

  bool get isAccountTransfer => SystemCategoryIds.isAccountTransfer(categoryId);

  bool get isSystemTransaction => SystemCategoryIds.isSystem(categoryId);

  bool get isTransferLeg =>
      transferGroupId != null && transferGroupId!.isNotEmpty;

  bool get isManagedLedgerRow =>
      id.startsWith(BillingUtils.paymentReceiptPrefix) ||
      (transferGroupId?.startsWith(SavingsMovement.idPrefix) ?? false);
}
