import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';

abstract class GoldPriceService {
  Future<double?> fetchPricePerGram({required String currency});
  double? get cachedPrice;
  Stream<double> get priceStream;
  Future<void> scheduleDailyRefresh();
}

class ExpiryNotificationService {
  static const int _expiryRangeStart = 4000;
  static const int _expiryRangeEnd = 4999;

  Future<void> scheduleForAccount(AccountModel account) async {
    if (account.cardExpiryDate == null || account.cardExpiryDate!.isEmpty) {
      return;
    }

    final parts = account.cardExpiryDate!.split('/');
    if (parts.length != 2) return;

    final month = int.tryParse(parts[0]) ?? 0;
    final year = int.tryParse(parts[1]) ?? 0;
    if (month < 1 || month > 12) return;

    final now = DateTime.now();
    final expiry = DateTime(2000 + year, month);
    if (expiry.isBefore(now)) return;

    final id =
        _expiryRangeStart +
        (int.tryParse(account.id.replaceAll(RegExp(r'[^0-9]'), '')) ??
            account.hashCode.abs());

    for (int days = 10; days >= 1; days -= days > 2 ? 3 : 1) {
      if (days == 3) continue; // skip 3, go 10, 7, 4, 2, 1
      final notifyDate = expiry.subtract(Duration(days: days));
      if (notifyDate.isAfter(now)) {
        await NotificationRepository.scheduleDailyNotification(
          channelId: 'card_expiry',
          channelName: 'Card Expiry Reminders',
          channelDescription: 'Notify before card expiry',
          id: id + days,
          title: 'Card Expiring Soon',
          body: 'Your ${account.title} card expires in $days day(s).',
          scheduledDate: notifyDate,
          payload: account.id,
        );
      }
    }
  }

  Future<void> cancelForAccount(String accountId) async {
    final baseId =
        int.tryParse(accountId.replaceAll(RegExp(r'[^0-9]'), '')) ??
        accountId.hashCode;
    for (int i = _expiryRangeStart; i <= _expiryRangeEnd; i++) {
      await NotificationRepository.cancelNotificationById(i + baseId % 100);
    }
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
    return NotificationRepository.isPermissionGranted();
  }

  Future<bool> requestPermission() async {
    await NotificationRepository.requestPermissions();
    return NotificationRepository.isPermissionGranted();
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
