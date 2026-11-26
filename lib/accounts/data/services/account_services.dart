import 'package:budget_wise/accounts/data/models/account_model.dart';

abstract class GoldPriceService {
  Future<double?> fetchPricePerGram({required String currency});
  double? get cachedPrice;
  Stream<double> get priceStream;
  Future<void> scheduleDailyRefresh();
}

class ExpiryNotificationService {
  Future<void> scheduleForAccount(AccountModel account) async {
    // Implementation delegates to NotificationRepository
  }

  Future<void> cancelForAccount(String accountId) async {
    // Implementation delegates to NotificationRepository
  }

  Future<void> rescheduleForAccount(AccountModel account) async {
    await cancelForAccount(account.id);
    await scheduleForAccount(account);
  }

  Future<void> rescheduleAll(List<AccountModel> accounts) async {
    for (final account in accounts) {
      await rescheduleForAccount(account);
    }
  }

  Future<bool> hasPermission() async {
    return false;
  }

  Future<bool> requestPermission() async {
    return false;
  }
}

class AccountFormAggregator {
  bool isValid({
    required String accountName,
    required String? currency,
    required double balance,
  }) {
    return accountName.isNotEmpty &&
        currency != null &&
        currency.isNotEmpty &&
        balance > 0;
  }

  List<String> validate({
    required String accountName,
    required String? currency,
    required double balance,
  }) {
    final errors = <String>[];
    if (accountName.isEmpty) {
      errors.add('Account name is required');
    }
    if (currency == null || currency.isEmpty) {
      errors.add('Currency is required');
    }
    if (balance <= 0) {
      errors.add('Balance must be greater than 0');
    }
    return errors;
  }
}
