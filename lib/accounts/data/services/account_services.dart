import 'dart:developer';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class GoldPriceService {
  Future<double?> fetchPricePerGram({required String currency});
  double? get cachedPrice;
  Stream<double> get priceStream;
  Future<void> scheduleDailyRefresh();
}

typedef _AccountAlertSettings = ({
  ({String title, DateTime date})? expiry,
  bool lowBalanceEnabled,
});

class AccountNotificationService {
  static const _accountIdsKey = 'account_notification_ids';
  // The other local notification families use nonnegative IDs.
  static const _firstId = -100000;
  static const _reminderDays = [10, 5, 2, 1];
  static final _expiryFormat = RegExp(r'^(0[1-9]|1[0-2])/(\d{2})$');

  Future<void> _pending = Future.value();
  Map<String, _AccountAlertSettings> _desired = {};
  Map<String, _AccountAlertSettings>? _applied;

  Future<void> reconcile(
    Iterable<AccountModel> accounts, {
    required bool expiryEnabled,
    required bool lowBalanceEnabled,
  }) {
    final desired = {
      for (final account in accounts)
        account.id: (
          expiry: expiryEnabled ? _expiryFor(account) : null,
          lowBalanceEnabled:
              lowBalanceEnabled && account.lowBalanceAlertEnabled,
        ),
    };
    if (mapEquals(_desired, desired) && mapEquals(_applied, desired)) {
      return _pending;
    }
    _desired = desired;

    return _enqueue(() async {
      final desired = _desired;
      final previous = _applied;
      if (mapEquals(previous, desired)) return;

      final prefs = await SharedPreferences.getInstance();
      final ids = prefs.getStringList(_accountIdsKey) ?? [];
      for (var index = 0; index < ids.length; index++) {
        final accountId = ids[index];
        final account = desired[accountId];
        final oldAccount = previous?[accountId];
        if (previous == null || oldAccount?.expiry != account?.expiry) {
          for (var offset = 0; offset < _reminderDays.length; offset++) {
            await NotificationRepository.cancelNotificationById(
              _id(index, offset),
            );
          }
        }
        if (account?.lowBalanceEnabled != true &&
            (previous == null || oldAccount?.lowBalanceEnabled == true)) {
          await NotificationRepository.cancelNotificationById(
            _id(index, _reminderDays.length),
          );
        }
      }

      for (final entry in desired.entries) {
        final expiry = entry.value.expiry;
        if (expiry == null || expiry == previous?[entry.key]?.expiry) continue;
        for (var offset = 0; offset < _reminderDays.length; offset++) {
          final days = _reminderDays[offset];
          final date = expiry.date;
          final sendAt = DateTime(date.year, date.month, date.day - days, 9);
          if (!sendAt.isAfter(DateTime.now())) continue;
          final index = await _indexFor(prefs, ids, entry.key);
          await NotificationRepository.scheduledNotification(
            channelId: 'card_expiry',
            channelName: 'Card Expiry Reminders',
            channelDescription: 'Notify before card expiry',
            id: _id(index, offset),
            title: 'Card Expiring Soon',
            body: 'Your ${expiry.title} card expires in $days day(s).',
            scheduledDate: sendAt,
            payload: 'nav_account_${entry.key}',
          );
        }
      }
      _applied = desired;
    });
  }

  Future<void> notifyLowBalance(
    AccountModel previous,
    AccountModel current, {
    required bool Function() canNotify,
  }) {
    final threshold = current.lowBalanceAlertAmount;
    if (!current.lowBalanceAlertEnabled ||
        !(previous.balance > threshold && current.balance <= threshold)) {
      return Future.value();
    }
    return _enqueue(() async {
      if (!canNotify()) return;
      final prefs = await SharedPreferences.getInstance();
      final ids = prefs.getStringList(_accountIdsKey) ?? [];
      final index = await _indexFor(prefs, ids, current.id);
      if (!canNotify()) return;

      await NotificationRepository.instantNotification(
        channelId: 'low_balance_alerts',
        channelName: 'Low Balance Alerts',
        channelDescription: 'Alerts when account balance is low',
        id: _id(index, _reminderDays.length),
        title: 'Low Balance Warning',
        body:
            'Your account ${current.title} balance has dropped below your threshold.',
        payload: 'nav_account_${current.id}',
      );
    });
  }

  static ({String title, DateTime date})? _expiryFor(AccountModel account) {
    if (account.accountType != AccountType.card) return null;
    final match = _expiryFormat.firstMatch(
      account.cardExpiryDate?.trim() ?? '',
    );
    if (match == null) return null;
    final month = int.parse(match[1]!);
    final year = 2000 + int.parse(match[2]!);
    return (title: account.title, date: DateTime(year, month + 1, 0));
  }

  static int _id(int index, int offset) =>
      _firstId - index * (_reminderDays.length + 1) - offset;

  static Future<int> _indexFor(
    SharedPreferences prefs,
    List<String> ids,
    String accountId,
  ) async {
    final existing = ids.indexOf(accountId);
    if (existing >= 0) return existing;

    // Keep the allocation after deletion so IDs are stable and never reused.
    ids.add(accountId);
    if (!await prefs.setStringList(_accountIdsKey, ids)) {
      throw StateError('Could not save account notification IDs');
    }
    return ids.length - 1;
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    _pending = _pending.then((_) => operation()).catchError((
      Object error,
      StackTrace stackTrace,
    ) {
      log(
        'Account notification operation failed',
        error: error,
        stackTrace: stackTrace,
      );
    });
    return _pending;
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
