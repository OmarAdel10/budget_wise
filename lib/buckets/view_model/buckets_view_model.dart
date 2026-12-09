import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/buckets/data/models/savings_movement.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:budget_wise/buckets/data/models/saving_goal_model.dart';
import 'package:budget_wise/buckets/view_model/buckets_event.dart';
import 'package:budget_wise/buckets/view_model/buckets_state.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/settings/view_model/settings_state.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:uuid/uuid.dart';

class _RecoverSavings extends BucketsEvent {
  const _RecoverSavings();
}

typedef _ContributionReceipt = ({int sequence, int amount});

class BucketsBloc extends HydratedBloc<BucketsEvent, BucketsState> {
  final SettingsBloc settingsBloc;
  final String ledgerOwnerId;
  final AccountBloc accountBloc;
  final TransactionBloc transactionBloc;
  late final StreamSubscription<SettingsState> _reminderSettings;
  late final StreamSubscription<BucketsState> _reminderGoals;
  Future<void> _reminderWork = Future<void>.value();
  String? _reminderSignature;
  final _receipts = <String, _ContributionReceipt>{};
  SavingGoalModel? _pendingGoal;
  SavingsMovement? _pendingMovement;
  bool _snapshotNeedsFlush = false;
  String? _releaseAfterFlush;

  BucketsBloc({
    required this.settingsBloc,
    required this.ledgerOwnerId,
    required this.accountBloc,
    required this.transactionBloc,
  }) : super(const BucketsStateInitial(savingsList: [])) {
    _reminderSettings = settingsBloc.stream.listen((_) => _refreshReminders());
    _reminderGoals = stream.listen((_) => _refreshReminders());
    _refreshReminders();

    // Recovery and all goal edits share one queue. The journal describes at
    // most one unapplied create or movement at any instant.
    on<BucketsEvent>(
      _handleEvent,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    if (_pendingMovement case final movement?) {
      accountBloc.holdSavingsMovement(movement);
    }
    add(const _RecoverSavings());
  }

  Future<void> _handleEvent(
    BucketsEvent event,
    Emitter<BucketsState> emit,
  ) async {
    final completion = switch (event) {
      BucketsEventCreateGoal(:final completer) => completer,
      BucketsEventEditGoal(:final completer) => completer,
      BucketsEventBulkCreate(:final completer) => completer,
      _ => null,
    };
    try {
      if (_snapshotNeedsFlush) await _persistSavingsNow();
      await _recover(emit);

      if (event is BucketsEventCreateGoal) {
        await _beginGoal(event.model, emit);
      } else if (event is BucketsEventEditGoal) {
        final existing = _findGoal(event.model.id);
        final requested = event.model;
        if (existing.userId != ledgerOwnerId ||
            requested.currency != existing.currency) {
          throw const SavingsMovementRejected(
            'savings_currency_or_owner_changed',
          );
        }
        final sourceChanged =
            requested.sourceAccountId != existing.sourceAccountId;
        if (sourceChanged &&
            (!canChangeSavingsSource(existing) ||
                !_validSource(_account(requested.sourceAccountId), existing))) {
          throw const SavingsMovementRejected('invalid_savings_accounts');
        }
        final edited = existing.copyWith(
          sourceAccountId: requested.sourceAccountId,
          name: requested.name,
          colorValue: requested.colorValue,
          targetAmount: requested.targetAmount,
          targetDate: requested.targetDate,
          targetDays: requested.targetDays,
          method: requested.method,
          constantAmount: requested.constantAmount,
          updatedAt: DateTime.now(),
          isSynced: false,
        );
        if (sourceChanged && edited.savingAccountId.isEmpty) {
          await _linkSavingsAccount(edited, emit);
        } else {
          await _publish(emit, [
            for (final goal in state.savingsList)
              goal.id == edited.id ? edited : goal,
          ]);
        }
      } else if (event is BucketsEventDeleteGoal) {
        final existing = _findGoal(event.goalId);
        if (existing.userId != ledgerOwnerId) {
          throw const SavingsMovementRejected('different_savings_owner');
        }
        await _publish(emit, [
          for (final goal in state.savingsList)
            if (goal.id != existing.id) goal,
        ]);
      } else if (event is BucketsEventToggleDayContribution) {
        final goal = _findGoal(event.goalId);
        final completed = goal.completedDays.contains(event.day);
        if (event.expectedCompleted == null ||
            event.expectedCompleted == completed) {
          await _beginMovement(
            goal,
            event.day,
            completed ? 0 : goal.getAmountForDay(event.day),
            false,
            emit,
          );
        }
      } else if (event is BucketsEventUpdateCustomAmount) {
        final goal = _findGoal(event.goalId);
        if (goal.method != SavingGoalMethod.custom) {
          throw const SavingsMovementRejected('invalid_savings_method');
        }
        await _beginMovement(goal, event.day, event.amount, true, emit);
      } else if (event is BucketsEventBulkCreate) {
        final seenKeys = state.savingsList.map(_savingGoalImportKey).toSet();
        for (final goal in event.goals) {
          if (seenKeys.add(_savingGoalImportKey(goal))) {
            await _beginGoal(goal, emit, imported: true);
          }
        }
      }
      completion?.complete();
    } catch (error, stack) {
      log('Local savings operation failed', error: error, stackTrace: stack);
      completion?.completeError(error, stack);
      emit(
        BucketsStateError(
          message: error is SavingsMovementRejected
              ? error.code
              : 'savings_storage_error',
          savingsList: state.savingsList,
        ),
      );
    }
  }

  SavingGoalModel _findGoal(String id) =>
      state.savingsList.firstWhere((goal) => goal.id == id);

  String _receiptKey(String goalId, int day) =>
      '${Uri.encodeComponent(goalId)}:$day';

  bool canChangeSavingsSource(SavingGoalModel goal) {
    final prefix = '${Uri.encodeComponent(goal.id)}:';
    return !_receipts.entries.any(
      (entry) => entry.key.startsWith(prefix) && entry.value.amount > 0,
    );
  }

  Future<void> _persistSavingsNow() async {
    _snapshotNeedsFlush = true;
    await HydratedBloc.storage.write(storageToken, toJson(state));
    _snapshotNeedsFlush = false;
    if (_releaseAfterFlush case final movementId?) {
      accountBloc.releaseSavingsMovement(movementId);
      _releaseAfterFlush = null;
    }
  }

  Future<void> _publish(
    Emitter<BucketsState> emit,
    List<SavingGoalModel> goals, {
    String? completedGoalName,
  }) async {
    emit(
      BucketsStateSuccess(
        savingsList: goals,
        showCompletionToast: completedGoalName != null,
        completedGoalName: completedGoalName,
      ),
    );
    await _persistSavingsNow();
    _syncToSharedPreferences(goals);
  }

  Future<void> _beginGoal(
    SavingGoalModel requested,
    Emitter<BucketsState> emit, {
    bool imported = false,
  }) async {
    final id = requested.id.isEmpty ? const Uuid().v4() : requested.id;
    if (state.savingsList.any((goal) => goal.id == id)) return;
    final goal = requested.copyWith(
      id: id,
      userId: ledgerOwnerId,
      isSynced: false,
    );
    final source = _account(goal.sourceAccountId);
    if (!_validSource(source, goal)) {
      if (!imported) {
        throw const SavingsMovementRejected('invalid_savings_accounts');
      }
      // An imported legacy plan may not include a local funding account.
      await _publish(emit, [...state.savingsList, goal]);
      return;
    }
    await _linkSavingsAccount(goal, emit);
  }

  Future<void> _linkSavingsAccount(
    SavingGoalModel goal,
    Emitter<BucketsState> emit,
  ) async {
    final current = _account(goal.savingAccountId);
    if (current != null && !_validDestination(current, goal)) {
      throw const SavingsMovementRejected('invalid_savings_accounts');
    }
    final destination =
        current?.id ?? 'savings-account:${Uri.encodeComponent(goal.id)}';
    if (destination == goal.sourceAccountId) {
      throw const SavingsMovementRejected('invalid_savings_accounts');
    }
    _pendingGoal = goal.copyWith(savingAccountId: destination);
    await _persistSavingsNow();
    await _recover(emit);
  }

  AccountModel? _account(String id) => accountBloc.state.accountsList
      .where((account) => account.id == id)
      .firstOrNull;

  bool _validSource(AccountModel? account, SavingGoalModel goal) =>
      account != null &&
      account.id.isNotEmpty &&
      account.id != goal.savingAccountId &&
      account.userId == goal.userId &&
      account.accountType != AccountType.gold &&
      account.currency == goal.currency;

  bool _validDestination(AccountModel account, SavingGoalModel goal) =>
      account.id != goal.sourceAccountId &&
      account.userId == goal.userId &&
      account.accountType == AccountType.saving &&
      account.currency == goal.currency;

  Future<void> _beginMovement(
    SavingGoalModel goal,
    int day,
    double requested,
    bool customAmount,
    Emitter<BucketsState> emit,
  ) async {
    if (goal.userId != ledgerOwnerId ||
        day <= 0 ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(goal.currency)) {
      throw const SavingsMovementRejected('invalid_savings_contribution');
    }
    final key = _receiptKey(goal.id, day);
    final receipt = _receipts[key];
    if (goal.completedDays.contains(day) && receipt == null) {
      // Legacy completions say a day was funded without saving its amount.
      throw const SavingsMovementRejected('legacy_contribution_unverified');
    }
    final previous = receipt?.amount ?? 0;
    final next = SavingsMovement.toMinorUnits(requested, goal.currency);
    if (goal.targetDays > 0 &&
        day > goal.targetDays &&
        (previous == 0 || next > previous)) {
      throw const SavingsMovementRejected('invalid_savings_contribution');
    }
    if (next == previous) {
      if (customAmount && next == 0 && !goal.customAmounts.containsKey(day)) {
        final draft = goal.copyWith(
          customAmounts: {...goal.customAmounts, day: 0},
        );
        await _publish(emit, [
          for (final item in state.savingsList)
            item.id == draft.id ? draft : item,
        ]);
      }
      return;
    }

    if (!_validSource(_account(goal.sourceAccountId), goal)) {
      throw const SavingsMovementRejected('invalid_savings_accounts');
    }
    if (goal.savingAccountId.isEmpty) {
      await _linkSavingsAccount(goal, emit);
      goal = _findGoal(goal.id);
    }
    final destination = _account(goal.savingAccountId);
    if (destination == null || !_validDestination(destination, goal)) {
      throw const SavingsMovementRejected('invalid_savings_accounts');
    }

    _pendingMovement = SavingsMovement(
      goalId: goal.id,
      goalName: goal.name,
      day: day,
      sequence: (receipt?.sequence ?? 0) + 1,
      ownerId: ledgerOwnerId,
      currency: goal.currency,
      sourceAccountId: goal.sourceAccountId,
      savingAccountId: goal.savingAccountId,
      previousAmount: previous,
      nextAmount: next,
      customAmount: customAmount,
      date: DateTime.now(),
    );
    accountBloc.holdSavingsMovement(_pendingMovement!);
    await _persistSavingsNow();
    await _recover(emit);
  }

  Future<void> _recover(Emitter<BucketsState> emit) async {
    final goal = _pendingGoal;
    if (goal != null) {
      try {
        if (goal.userId != ledgerOwnerId) {
          throw const SavingsMovementRejected('different_savings_owner');
        }
        await accountBloc.ensureSavingsAccount(
          AccountModel(
            id: goal.savingAccountId,
            userId: goal.userId,
            accountType: AccountType.saving,
            title: goal.name,
            accountIcon: PhosphorIconsBold.tipJar,
            initialBalance: 0,
            balance: 0,
            currency: goal.currency,
            createdAt: goal.createdAt,
            updatedAt: goal.createdAt,
          ),
        );
      } on SavingsMovementRejected {
        _pendingGoal = null;
        await _persistSavingsNow();
        rethrow;
      }
      final exists = state.savingsList.any((item) => item.id == goal.id);
      _pendingGoal = null;
      await _publish(emit, [
        for (final item in state.savingsList) item.id == goal.id ? goal : item,
        if (!exists) goal,
      ]);
    }

    final movement = _pendingMovement;
    if (movement == null) return;
    final original = _findGoal(movement.goalId);
    final key = _receiptKey(original.id, movement.day);
    if (movement.ownerId != ledgerOwnerId ||
        movement.ownerId != original.userId ||
        movement.savingAccountId != original.savingAccountId ||
        movement.sourceAccountId != original.sourceAccountId ||
        movement.currency != original.currency ||
        (_receipts[key]?.amount ?? 0) != movement.previousAmount ||
        (_receipts[key]?.sequence ?? 0) + 1 != movement.sequence) {
      throw StateError('Unverified savings recovery record.');
    }
    final current =
        original.currentAmount +
        SavingsMovement.fromMinorUnits(movement.delta, movement.currency);
    if (!current.isFinite || current < -0.000000001) {
      throw StateError('Invalid savings progress after movement.');
    }
    try {
      await accountBloc.applySavingsMovement(movement);
    } on SavingsMovementRejected {
      // This means the account handler rejected the operation before writing
      // either balance. An uncertain write takes the recovery path instead.
      _pendingMovement = null;
      _releaseAfterFlush = movement.id;
      await _persistSavingsNow();
      rethrow;
    }
    await transactionBloc.publishSavingsMovement(movement);

    final days = {...original.completedDays};
    final dates = {...original.contributionDates};
    final custom = {...original.customAmounts};
    if (movement.nextAmount > 0) {
      days.add(movement.day);
      dates.putIfAbsent(movement.day, () => movement.date);
    } else {
      days.remove(movement.day);
      dates.remove(movement.day);
    }
    if (movement.customAmount) {
      custom[movement.day] = SavingsMovement.fromMinorUnits(
        movement.nextAmount,
        movement.currency,
      );
    }
    final updated = original.copyWith(
      currentAmount: current < 0 ? 0 : current,
      completedDays: days.toList(),
      contributionDates: dates,
      customAmounts: custom,
      updatedAt: movement.date,
      isSynced: false,
    );
    _receipts[key] = (sequence: movement.sequence, amount: movement.nextAmount);
    _pendingMovement = null;
    _releaseAfterFlush = movement.id;
    await _publish(
      emit,
      [
        for (final goal in state.savingsList)
          goal.id == updated.id ? updated : goal,
      ],
      completedGoalName: !original.isCompleted && updated.isCompleted
          ? updated.name
          : null,
    );
  }

  void _syncToSharedPreferences(List<SavingGoalModel> goals) {
    final List<Map<String, dynamic>> mapList = goals
        .map((s) => s.toMap())
        .toList();
    settingsBloc.add(SettingsEventSyncSavingsSnapshot(mapList));
  }

  String _savingGoalImportKey(SavingGoalModel goal) {
    return [
      goal.name.toLowerCase(),
      goal.currency.toLowerCase(),
      goal.sourceAccountId.toLowerCase(),
    ].join('|');
  }

  bool get _savingsRemindersEnabled =>
      settingsBloc.state.model.allNotificationsEnabled &&
      settingsBloc.state.model.savingsNotificationsEnabled;

  void _refreshReminders() {
    final enabled = _savingsRemindersEnabled;
    final goals = state.savingsList.where((goal) => !goal.isCompleted).toList();
    final signature = jsonEncode([
      enabled,
      for (final goal in goals)
        [
          goal.id,
          goal.name,
          goal.targetDate.toIso8601String(),
          goal.createdAt.toIso8601String(),
          goal.completedDays,
        ],
    ]);
    if (signature == _reminderSignature) return;
    _reminderSignature = signature;
    _reminderWork = _reminderWork.then((_) async {
      if (isClosed || signature != _reminderSignature) return;
      try {
        await NotificationRepository.notificationInit();
        final plugin = NotificationRepository.notifications;
        for (final pending in await plugin.pendingNotificationRequests()) {
          if (pending.payload?.startsWith('saving_goal_') ?? false) {
            await plugin.cancel(id: pending.id);
          }
        }
        if (!enabled) {
          for (final delivered in await plugin.getActiveNotifications()) {
            final id = delivered.id;
            if (id != null &&
                (delivered.channelId == 'saving_alerts' ||
                    id == 998 ||
                    id == 999)) {
              await plugin.cancel(id: id);
            }
          }
          return;
        }
        final now = DateTime.now();
        for (final goal in goals) {
          if (isClosed ||
              !_savingsRemindersEnabled ||
              signature != _reminderSignature) {
            return;
          }
          await _scheduleGoalReminders(goal, now);
        }
      } catch (error) {
        if (_reminderSignature == signature) _reminderSignature = null;
        log('Could not refresh savings reminders', error: error);
      }
    });
  }

  Future<void> _scheduleGoalReminders(
    SavingGoalModel goal,
    DateTime now,
  ) async {
    final createdDay = DateTime.utc(
      goal.createdAt.year,
      goal.createdAt.month,
      goal.createdAt.day,
    );
    final target = goal.targetDate;
    final deadline = DateTime(target.year, target.month, target.day, 14);
    for (var offset = 0; offset < 7; offset++) {
      final date = DateTime(now.year, now.month, now.day + offset, 14);
      final day =
          DateTime.utc(
            date.year,
            date.month,
            date.day,
          ).difference(createdDay).inDays +
          1;
      if (date.isAfter(now) &&
          date.isBefore(deadline) &&
          day > 0 &&
          !goal.completedDays.contains(day)) {
        await _scheduleGoalReminder(goal, date, 'contribution');
      }
    }
    if (deadline.isAfter(now)) {
      await _scheduleGoalReminder(goal, deadline, 'deadline');
    }
  }

  Future<void> _scheduleGoalReminder(
    SavingGoalModel goal,
    DateTime scheduledDate,
    String kind,
  ) {
    final key = '${goal.id}:$kind:${scheduledDate.toIso8601String()}';
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    final isDeadline = kind == 'deadline';
    return NotificationRepository.scheduledNotification(
      channelId: 'saving_alerts',
      channelName: 'Savings Alerts',
      channelDescription: 'Alerts for savings goals',
      id: 0x30000000 | (hash & 0x0fffffff),
      title: isDeadline ? 'Savings Goal Deadline' : 'Daily Saving Reminder',
      body: isDeadline
          ? 'Today is the deadline for ${goal.name}. Check your progress!'
          : 'Remember to save for ${goal.name} today.',
      scheduledDate: scheduledDate,
      payload: 'saving_goal_${goal.id}',
    );
  }

  @override
  Future<void> close() async {
    await _reminderSettings.cancel();
    await _reminderGoals.cancel();
    return super.close();
  }

  @override
  BucketsState? fromJson(Map<String, dynamic> json) {
    try {
      final List<dynamic>? list = json['savingsList'];
      if (list == null) {
        return const BucketsStateSuccess(savingsList: []);
      }
      final List<SavingGoalModel> savingsList = list
          .map((e) => SavingGoalModel.fromMap(e))
          .toList();

      final receipts = json['localContributionReceipts'];
      if (receipts is Map) {
        for (final entry in receipts.entries) {
          final receipt = entry.value as Map;
          _receipts[entry.key as String] = (
            sequence: receipt['sequence'] as int,
            amount: receipt['amount'] as int,
          );
        }
      }
      final pendingGoal = json['pendingLinkedSavingsGoal'];
      if (pendingGoal is Map) {
        _pendingGoal = SavingGoalModel.fromMap(
          Map<String, dynamic>.from(pendingGoal),
        );
      }
      final pendingMovement = json['pendingSavingsMovement'];
      if (pendingMovement is Map) {
        _pendingMovement = SavingsMovement.fromMap(
          Map<String, dynamic>.from(pendingMovement),
        );
      }

      _syncToSharedPreferences(savingsList);

      return BucketsStateSuccess(savingsList: savingsList);
    } catch (e) {
      log('Error During Savings Serialization: $e');
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(BucketsState state) {
    return {
      'savingsList': state.savingsList.map((goal) => goal.toMap()).toList(),
      if (_receipts.isNotEmpty)
        'localContributionReceipts': {
          for (final entry in _receipts.entries)
            entry.key: {
              'sequence': entry.value.sequence,
              'amount': entry.value.amount,
            },
        },
      if (_pendingGoal case final goal?)
        'pendingLinkedSavingsGoal': goal.toMap(),
      if (_pendingMovement case final movement?)
        'pendingSavingsMovement': movement.toMap(),
    };
  }
}
