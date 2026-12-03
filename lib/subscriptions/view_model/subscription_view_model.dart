import 'dart:async';
import 'dart:developer';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';

import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:budget_wise/auth/data/repositories/auth_repository.dart';
import 'package:budget_wise/l10n/app_localizations.dart';
import 'package:budget_wise/settings/view_model/settings_state.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/subscriptions/data/models/subscription_model.dart';
import 'package:budget_wise/subscriptions/data/repositories/subscription_repository.dart';
import 'package:budget_wise/subscriptions/data/utils/billing_utils.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_event.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_state.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';

class SubscriptionBloc
    extends HydratedBloc<SubscriptionEvent, SubscriptionState> {
  final SubscriptionRepository subscriptionRepository;
  final AuthRepository authRepository;
  final SettingsBloc settingsBloc;
  final AccountBloc accountBloc;
  final TransactionBloc transactionBloc;

  static const _reminderPayloadPrefix = 'subscription_';
  static const _reminderIdStart = 0x40000000;
  static const _reminderIdCount = 0x20000000;
  static const _reminderChannelId = 'subscription_alerts';
  static const _legacyReminderChannelId = 'subscription_transactions';

  late final StreamSubscription<User?> _authSubscription;
  late final StreamSubscription<SettingsState> _settingsSubscription;
  Future<void> _reminderQueue = Future<void>.value();
  final _paymentsInProgress = <String>{};

  bool get _remindersEnabled =>
      settingsBloc.state.model.allNotificationsEnabled &&
      settingsBloc.state.model.subscriptionNotificationsEnabled;

  SubscriptionBloc({
    required this.subscriptionRepository,
    required this.authRepository,
    required this.settingsBloc,
    required this.accountBloc,
    required this.transactionBloc,
  }) : super(const SubscriptionInitial()) {
    _authSubscription = authRepository.authStateChanges.listen((user) {
      if (user != null && settingsBloc.state.model.hasLoggedIn) {
        add(SubscriptionsLoadRequested());
      }
    });

    var remindersEnabled = _remindersEnabled;
    _settingsSubscription = settingsBloc.stream.listen((settingsState) {
      final enabled =
          settingsState.model.allNotificationsEnabled &&
          settingsState.model.subscriptionNotificationsEnabled;
      if (enabled != remindersEnabled) {
        remindersEnabled = enabled;
        _queueReminderReconciliation();
      }
    });

    on<SubscriptionsLoadRequested>((event, emit) async {
      emit(
        SubscriptionLoading(
          subscriptions: state.subscriptions,
          totalMonthlySpend: state.totalMonthlySpend,
        ),
      );
      try {
        final remoteSubscriptions = await subscriptionRepository
            .fetchAllSubscriptions();
        final localMap = {for (var s in state.subscriptions) s.id: s};
        final updatedList = <SubscriptionModel>[];

        for (var remote in remoteSubscriptions) {
          final local = localMap[remote.id];
          if (local == null || remote.updatedAt.isAfter(local.updatedAt)) {
            updatedList.add(remote);
          } else {
            updatedList.add(local);
          }
          localMap.remove(remote.id);
        }
        updatedList.addAll(localMap.values);

        emit(
          SubscriptionLoadSuccess(
            subscriptions: updatedList,
            totalMonthlySpend: _calculateTotalMonthlySpend(updatedList),
          ),
        );
        _queueReminderReconciliation();
      } catch (e) {
        log('Failed to load subscriptions: $e');
        emit(
          SubscriptionError(
            subscriptions: state.subscriptions,
            totalMonthlySpend: state.totalMonthlySpend,
            message: e.toString(),
          ),
        );
      }
    });

    on<SubscriptionAdded>((event, emit) async {
      final userId = authRepository.currentUser?.uid ?? '';
      final newSubscription = event.subscription.copyWith(
        id: event.subscription.id.isEmpty
            ? const Uuid().v4()
            : event.subscription.id,
        userId: userId,
        isSynced: false,
      );

      final updatedList = [...state.subscriptions, newSubscription];
      emit(
        SubscriptionLoadSuccess(
          subscriptions: updatedList,
          totalMonthlySpend: _calculateTotalMonthlySpend(updatedList),
        ),
      );

      _queueReminderReconciliation({newSubscription.id});

      if (settingsBloc.state.model.hasLoggedIn) {
        try {
          await subscriptionRepository.addSubscription(newSubscription);
          add(SubscriptionUpdated(newSubscription.copyWith(isSynced: true)));
        } catch (e) {
          log('Failed to sync added subscription: $e');
        }
      }
    });

    on<SubscriptionBulkCreate>((event, emit) async {
      try {
        if (event.subscriptions.isEmpty) {
          event.completer?.complete();
          return;
        }

        final userId = authRepository.currentUser?.uid ?? '';
        final normalizedSubscriptions = <SubscriptionModel>[];
        final seenKeys = <String>{};

        for (final subscription in event.subscriptions) {
          final normalized = subscription.copyWith(
            id: subscription.id.isEmpty ? const Uuid().v4() : subscription.id,
            userId: userId,
            isSynced: false,
          );

          if (seenKeys.add(_subscriptionImportKey(normalized))) {
            normalizedSubscriptions.add(normalized);
          }
        }

        if (normalizedSubscriptions.isEmpty) {
          event.completer?.complete();
          return;
        }

        final updatedList = [
          ...normalizedSubscriptions,
          ...state.subscriptions,
        ];
        emit(
          SubscriptionLoadSuccess(
            subscriptions: updatedList,
            totalMonthlySpend: _calculateTotalMonthlySpend(updatedList),
          ),
        );

        _queueReminderReconciliation({
          for (final subscription in normalizedSubscriptions) subscription.id,
        });

        if (settingsBloc.state.model.hasLoggedIn &&
            authRepository.currentUser != null) {
          final syncedSubscriptions = normalizedSubscriptions
              .map((subscription) => subscription.copyWith(isSynced: true))
              .toList();
          await subscriptionRepository.bulkAddSubscriptions(
            syncedSubscriptions,
          );

          final syncedIds = syncedSubscriptions.map((s) => s.id).toSet();
          final finalList = updatedList.map((subscription) {
            if (syncedIds.contains(subscription.id)) {
              return subscription.copyWith(isSynced: true);
            }
            return subscription;
          }).toList();

          emit(
            SubscriptionLoadSuccess(
              subscriptions: finalList,
              totalMonthlySpend: _calculateTotalMonthlySpend(finalList),
            ),
          );
        }

        event.completer?.complete();
      } catch (e) {
        event.completer?.completeError(e);
        log('Failed to bulk import subscriptions: $e');
        emit(
          SubscriptionError(
            subscriptions: state.subscriptions,
            totalMonthlySpend: state.totalMonthlySpend,
            message: e.toString(),
          ),
        );
      }
    });

    on<SubscriptionUpdated>((event, emit) async {
      if (_paymentsInProgress.contains(event.subscription.id)) return;
      final updatedSubscription = event.subscription.copyWith(isSynced: false);
      final updatedList = state.subscriptions.map((sub) {
        return sub.id == updatedSubscription.id ? updatedSubscription : sub;
      }).toList();

      emit(
        SubscriptionLoadSuccess(
          subscriptions: updatedList,
          totalMonthlySpend: _calculateTotalMonthlySpend(updatedList),
        ),
      );

      _queueReminderReconciliation({updatedSubscription.id});

      if (settingsBloc.state.model.hasLoggedIn &&
          !event.subscription.isSynced) {
        try {
          await subscriptionRepository.updateSubscription(updatedSubscription);
          // Recursively update to mark as synced without infinite loop
          final synced = event.subscription.copyWith(isSynced: true);
          final finalStateList = state.subscriptions
              .map((s) => s.id == synced.id ? synced : s)
              .toList();
          emit(
            SubscriptionLoadSuccess(
              subscriptions: finalStateList,
              totalMonthlySpend: _calculateTotalMonthlySpend(finalStateList),
            ),
          );
        } catch (e) {
          log('Failed to sync updated subscription: $e');
        }
      }
    });

    on<SubscriptionDeleted>((event, emit) async {
      if (_paymentsInProgress.contains(event.id)) return;
      final updatedList = state.subscriptions
          .where((s) => s.id != event.id)
          .toList();
      emit(
        SubscriptionLoadSuccess(
          subscriptions: updatedList,
          totalMonthlySpend: _calculateTotalMonthlySpend(updatedList),
        ),
      );

      _queueReminderReconciliation({event.id});

      if (settingsBloc.state.model.hasLoggedIn) {
        try {
          await subscriptionRepository.deleteSubscription(event.id);
        } catch (e) {
          log('Failed to delete remote subscription: $e');
        }
      }
    });

    on<SubscriptionPaid>(_recordPayment);

    _queueReminderReconciliation();
  }

  Future<void> payDueOccurrence({
    required String subscriptionId,
    required DateTime expectedDueDate,
    required AppLocalizations l10n,
    required VoidCallback onBudgetExceeded,
  }) {
    final completion = Completer<void>();
    add(
      SubscriptionPaid(
        subscriptionId,
        expectedDueDate: expectedDueDate,
        l10n: l10n,
        toastCallback: onBudgetExceeded,
        completion: completion,
      ),
    );
    return completion.future;
  }

  Future<void> _recordPayment(
    SubscriptionPaid event,
    Emitter<SubscriptionState> emit,
  ) async {
    if (!_paymentsInProgress.add(event.id)) {
      event.completion.completeError(StateError('Payment already in progress'));
      return;
    }
    try {
      final sub = state.subscriptions
          .where((item) => item.id == event.id)
          .firstOrNull;
      if (sub == null ||
          sub.inActive ||
          !sub.nextBillingDate.isAtSameMomentAs(event.expectedDueDate) ||
          !BillingUtils.isOverdue(sub.nextBillingDate)) {
        throw StateError('This payment occurrence is unavailable');
      }

      final receiptId = BillingUtils.paymentReceiptId(
        sub.id,
        sub.nextBillingDate,
      );
      final previousReceipt =
          transactionBloc.pendingDurableTransaction(receiptId) ??
          transactionBloc.state.transactionsList
              .where((item) => item.id == receiptId)
              .firstOrNull;
      final receipt =
          previousReceipt ?? _newPaymentReceipt(sub, receiptId, event.l10n);
      await transactionBloc.confirmDurableTransaction(
        receipt,
        onBudgetExceeded: event.toastCallback,
      );

      final latest = state.subscriptions
          .where((item) => item.id == sub.id)
          .firstOrNull;
      if (latest != null &&
          latest.nextBillingDate.isAtSameMomentAs(sub.nextBillingDate)) {
        final updated = latest.copyWith(
          lastPaidDate: receipt.transactionDate,
          nextBillingDate: BillingUtils.calculateNextBillingDate(
            lastBillingDate: sub.nextBillingDate,
            billingDay: sub.billingDay,
            cycle: sub.billingCycle,
          ),
          updatedAt: DateTime.now(),
          isSynced: false,
        );
        final updatedList = state.subscriptions
            .map((item) => item.id == sub.id ? updated : item)
            .toList();
        emit(
          SubscriptionLoadSuccess(
            subscriptions: updatedList,
            totalMonthlySpend: _calculateTotalMonthlySpend(updatedList),
          ),
        );
        await HydratedBloc.storage.write(storageToken, toJson(state));
        _queueReminderReconciliation({sub.id});
        if (settingsBloc.state.model.hasLoggedIn) {
          unawaited(
            subscriptionRepository.updateSubscription(updated).catchError((
              Object error,
              StackTrace stackTrace,
            ) {
              log(
                'Could not sync subscription payment',
                error: error,
                stackTrace: stackTrace,
              );
            }),
          );
        }
      }
      event.completion.complete();
    } catch (error, stackTrace) {
      event.completion.completeError(error, stackTrace);
    } finally {
      _paymentsInProgress.remove(event.id);
    }
  }

  TransactionModel _newPaymentReceipt(
    SubscriptionModel subscription,
    String id,
    AppLocalizations l10n,
  ) {
    final account = accountBloc.state.accountsList
        .where((item) => item.id == subscription.accountId)
        .firstOrNull;
    final currency = subscription.currency;
    final amount = subscription.amount;
    if (account == null || account.accountType == AccountType.gold) {
      throw StateError('The subscription requires a payment account');
    }
    if (account.currency != currency ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      throw StateError(
        'The payment account currency must match the subscription',
      );
    }
    final decimals =
        NumberFormat.simpleCurrency(name: currency).decimalDigits ?? 2;
    if (!amount.isFinite ||
        amount <= 0 ||
        amount != double.parse(amount.toStringAsFixed(decimals))) {
      throw StateError('Invalid subscription payment amount');
    }
    final now = DateTime.now();
    return TransactionModel(
      id: id,
      userId: authRepository.currentUser?.uid ?? '',
      description: '${subscription.name} Payment',
      transactionAmount: amount,
      transactionCurrency: currency,
      categoryId: subscription.categoryId,
      accountId: subscription.accountId,
      transactionDate: now,
      type: TransactionType.expense,
      createdAt: now,
      updatedAt: now,
      transactionNotes: l10n.subNote(
        subscription.name,
        DateFormat('EEEE, dd MMMM yyyy').format(now),
      ),
    );
  }

  void _queueReminderReconciliation([Set<String>? subscriptionIds]) {
    _reminderQueue = _reminderQueue.then((_) async {
      try {
        await _reconcileReminders(subscriptionIds);
      } catch (error, stackTrace) {
        log(
          'Failed to reconcile subscription reminders',
          error: error,
          stackTrace: stackTrace,
        );
      }
    });
  }

  Future<void> _reconcileReminders(Set<String>? subscriptionIds) async {
    final plugin = NotificationRepository.notifications;
    final pending = await plugin.pendingNotificationRequests();
    final occupied = {
      for (final request in pending) request.id: request.payload,
    };
    final enabled = _remindersEnabled;
    final subscriptions = {
      for (final sub in state.subscriptions)
        if (subscriptionIds == null || subscriptionIds.contains(sub.id))
          sub.id: sub,
    };
    final existingIds = {
      for (final request in pending)
        if (request.id >= _reminderIdStart &&
            request.id < _reminderIdStart + _reminderIdCount)
          request.payload: request.id,
    };
    final reminders = <int, (SubscriptionModel, DateTime, int)>{};
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);

    if (enabled) {
      for (final sub in subscriptions.values) {
        if (sub.id.isEmpty || sub.inActive || !sub.reminderEnabled) continue;

        final days = sub.remindBeforeDays < 0 ? 0 : sub.remindBeforeDays;
        final due = sub.nextBillingDate.toLocal();
        final dueDay = DateTime.utc(due.year, due.month, due.day);
        if (days > dueDay.difference(today).inDays) continue;

        final reminderDate = DateTime(
          due.year,
          due.month,
          due.day - days,
          due.hour,
          due.minute,
          due.second,
          due.millisecond,
          due.microsecond,
        );
        if (!reminderDate.isAfter(now)) continue;

        final payload = '$_reminderPayloadPrefix${sub.id}';
        final id = existingIds[payload] ?? _reminderId(sub.id, occupied);
        occupied[id] = payload;
        reminders[id] = (sub, reminderDate, days);
      }
    }

    for (final request in pending) {
      final payload = request.payload;
      if (payload == null || !payload.startsWith(_reminderPayloadPrefix)) {
        continue;
      }
      final subId = payload.substring(_reminderPayloadPrefix.length);
      if ((subscriptionIds == null || subscriptionIds.contains(subId)) &&
          !reminders.containsKey(request.id)) {
        await NotificationRepository.cancelNotificationById(request.id);
      }
    }

    for (final MapEntry(key: id, value: (sub, reminderDate, days))
        in reminders.entries) {
      if (!_remindersEnabled) break;
      final dueMessage = days == 0
          ? 'is due today'
          : 'is due in $days ${days == 1 ? 'day' : 'days'}';
      await NotificationRepository.scheduledNotification(
        channelId: _reminderChannelId,
        channelName: 'Subscription Reminders',
        channelDescription: 'Alerts for upcoming subscriptions',
        id: id,
        title: 'Upcoming Subscription',
        body:
            'Your ${sub.name} subscription of ${sub.amount} ${sub.currency} '
            '$dueMessage.',
        scheduledDate: reminderDate,
        payload: '$_reminderPayloadPrefix${sub.id}',
      );
    }

    if (!enabled && subscriptionIds == null) {
      for (final active in await plugin.getActiveNotifications()) {
        final id = active.id;
        if (id != null &&
            (active.channelId == _reminderChannelId ||
                active.channelId == _legacyReminderChannelId ||
                (active.payload?.startsWith(_reminderPayloadPrefix) ??
                    false))) {
          await NotificationRepository.cancelNotificationById(id);
        }
      }
    }
  }

  int _reminderId(String subId, Map<int, String?> occupied) {
    // String.hashCode is not guaranteed to persist across app restarts.
    var hash = 0;
    for (final codeUnit in subId.codeUnits) {
      hash = (31 * hash + codeUnit) & 0x7fffffff;
    }
    var id = _reminderIdStart + hash % _reminderIdCount;
    while (occupied.containsKey(id)) {
      id = _reminderIdStart + (id - _reminderIdStart + 1) % _reminderIdCount;
    }
    return id;
  }

  @override
  Future<void> close() async {
    await _authSubscription.cancel();
    await _settingsSubscription.cancel();
    await super.close();
    await _reminderQueue;
  }

  // Keep the legacy scalar meaningful for callers that use the app currency.
  double _calculateTotalMonthlySpend(List<SubscriptionModel> subscriptions) {
    final currency = settingsBloc.state.model.defaultCurrency;
    return subscriptions
        .where((item) => !item.inActive && item.currency == currency)
        .fold<double>(
          0,
          (total, item) =>
              total +
              BillingUtils.monthlyEquivalent(item.amount, item.billingCycle),
        );
  }

  String _subscriptionImportKey(SubscriptionModel subscription) {
    final dateKey = DateFormat('yyyy-MM-dd')
        .format(subscription.nextBillingDate);
    return [
      subscription.name.toLowerCase(),
      subscription.amount.toStringAsFixed(2),
      subscription.currency.toLowerCase(),
      subscription.categoryId.toLowerCase(),
      subscription.accountId.toLowerCase(),
      subscription.billingCycle.name,
      dateKey,
    ].join('|');
  }

  @override
  SubscriptionState? fromJson(Map<String, dynamic> json) {
    try {
      final List<dynamic> list = json['subscriptions'];
      final subscriptions = list
          .map((e) => SubscriptionModel.fromMap(e))
          .toList();
      return SubscriptionLoadSuccess(
        subscriptions: subscriptions,
        totalMonthlySpend: _calculateTotalMonthlySpend(subscriptions),
      );
    } catch (e) {
      log('Error deserializing SubscriptionState: $e');
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(SubscriptionState state) {
    return {
      'subscriptions': state.subscriptions.map((e) => e.toMap()).toList(),
    };
  }
}
