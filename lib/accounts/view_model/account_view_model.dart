import 'dart:async';
import 'dart:developer';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/data/services/account_services.dart';
import 'package:budget_wise/accounts/view_model/account_event.dart';
import 'package:budget_wise/accounts/view_model/account_state.dart';
import 'package:budget_wise/buckets/data/models/savings_movement.dart';
import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';
import 'package:budget_wise/sst/data/service/voice_recovery_conflict.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:uuid/uuid.dart';

typedef AppliedVoiceBalance = ({
  String accountId,
  String userId,
  String currency,
  double delta,
  DateTime revision,
});

class AccountBloc extends HydratedBloc<AccountEvent, AccountState> {
  bool canDeleteAccount(AccountModel account) {
    if (account.accountType == AccountType.saving && account.balance != 0) {
      return false;
    }
    final snapshot = HydratedBloc.storage.read('BucketsBloc');
    final goals = snapshot is Map ? snapshot['savingsList'] : null;
    return goals is! List ||
        !goals.whereType<Map>().any(
          (goal) =>
              goal['savingAccountId'] == account.id ||
              goal['sourceAccountId'] == account.id,
        );
  }

  final SettingsBloc settingsBloc;
  final String ledgerOwnerId;
  final _accountNotifications = AccountNotificationService();
  late final StreamSubscription<Object?> _settingsSubscription;
  late final StreamSubscription<AccountState> _accountSubscription;
  final _appliedVoice = <String, AppliedVoiceBalance>{};
  final _legacyAppliedIds = <String>{};
  final _appliedSavingsMovementIds = <String>{};
  final _pendingSavingsAccounts =
      <String, ({String debitId, String creditId})>{};
  final _legacyAccounts = <String, String>{};
  final _retainedAccounts = <String, AccountModel>{};
  final _preparedAccounts = <String, ({String accountId, String owner})>{};
  final _legacyCleanupAccounts = <String, String>{};
  final _markerCleanupInFlight = <String, AppliedVoiceBalance>{};

  bool voiceBalanceHeld(String accountId) =>
      _preparedAccounts.values.any((hold) => hold.accountId == accountId) ||
      _legacyCleanupAccounts.containsValue(accountId) ||
      _appliedVoice.values.any((marker) => marker.accountId == accountId) ||
      _markerCleanupInFlight.values.any(
        (marker) => marker.accountId == accountId,
      ) ||
      _legacyAccounts.containsValue(accountId) ||
      _legacyAppliedIds.any((id) => !_legacyAccounts.containsKey(id));

  bool hasVoiceBalance(String id) =>
      _appliedVoice.containsKey(id) ||
      _legacyAppliedIds.contains(id) ||
      _markerCleanupInFlight.containsKey(id) ||
      _legacyCleanupAccounts.containsKey(id);

  void holdPreparedVoiceBalance(TransactionModel tx) =>
      _preparedAccounts[tx.id] = (accountId: tx.accountId, owner: tx.userId);

  void releasePreparedVoiceBalance(String transactionId) =>
      _preparedAccounts.remove(transactionId);

  bool _hasForeignVoiceHold(String accountId) =>
      _preparedAccounts.values.any(
        (hold) => hold.accountId == accountId && hold.owner != ledgerOwnerId,
      ) ||
      [..._appliedVoice.values, ..._markerCleanupInFlight.values].any(
        (hold) => hold.accountId == accountId && hold.userId != ledgerOwnerId,
      );

  void verifyVoiceAccountOwner(AccountModel account, String owner) {
    if (owner != ledgerOwnerId ||
        account.userId != owner ||
        _hasForeignVoiceHold(account.id)) {
      throw const VoiceRecoveryConflict('account_owner_changed');
    }
    if (savingsMovementHeld(account.id)) {
      throw const VoiceRecoveryConflict(
        'account_contribution_in_progress',
        temporary: true,
      );
    }
  }

  Future<void> ensureSavingsAccount(AccountModel account) {
    final completed = Completer<void>();
    add(AccountEventEnsureSavingsAccount(account, completed));
    return completed.future;
  }

  Future<void> applySavingsMovement(SavingsMovement movement) {
    final completed = Completer<void>();
    add(AccountEventApplySavingsMovement(movement, completed));
    return completed.future;
  }

  bool hasAppliedSavingsMovement(String id) =>
      _appliedSavingsMovementIds.contains(id);

  void holdSavingsMovement(SavingsMovement movement) {
    _pendingSavingsAccounts[movement.id] = (
      debitId: movement.debitId,
      creditId: movement.creditId,
    );
  }

  void releaseSavingsMovement(String movementId) {
    _pendingSavingsAccounts.remove(movementId);
  }

  bool savingsMovementHeld(String accountId) => _pendingSavingsAccounts.values
      .any((pair) => pair.debitId == accountId || pair.creditId == accountId);

  bool _accountMutationHeld(String accountId) =>
      voiceBalanceHeld(accountId) || savingsMovementHeld(accountId);

  bool hasLegacyVoiceBalance(String id) => _legacyAppliedIds.contains(id);

  bool get hasUnboundLegacyVoiceBalance =>
      _legacyAppliedIds.any((id) => !_legacyAccounts.containsKey(id));

  void bindLegacyVoiceBalances(Iterable<TransactionModel> records) {
    for (final tx in records) {
      if (_legacyAppliedIds.contains(tx.id)) {
        _legacyAccounts[tx.id] = tx.accountId;
      }
    }
  }

  bool get hasVoiceBalanceHolds =>
      _appliedVoice.isNotEmpty ||
      _legacyAppliedIds.isNotEmpty ||
      _markerCleanupInFlight.isNotEmpty ||
      _legacyCleanupAccounts.isNotEmpty ||
      _preparedAccounts.isNotEmpty;

  DateTime _nextRevision(DateTime previous) {
    final now = DateTime.now();
    return now.isAfter(previous)
        ? now
        : previous.add(const Duration(microseconds: 1));
  }

  AccountBloc({required this.settingsBloc, required this.ledgerOwnerId})
    : super(AccountStateInitial(accountsList: [], netWorth: 0)) {
    on<AccountEventEnsureSavingsAccount>((event, emit) async {
      try {
        final account = event.account;
        if (account.id.isEmpty ||
            account.accountType != AccountType.saving ||
            account.initialBalance != 0 ||
            account.balance != 0) {
          throw const SavingsMovementRejected('invalid_savings_account');
        }
        final existing = state.accountsList
            .where((item) => item.id == account.id)
            .firstOrNull;
        if (existing == null) {
          final accounts = [...state.accountsList, account];
          emit(
            AccountStateSuccess(
              accountsList: accounts,
              netWorth: state.netWorth,
            ),
          );
          _syncToSharedPreferences(accounts);
        } else if (existing.accountType != AccountType.saving ||
            existing.userId != account.userId ||
            existing.currency != account.currency) {
          throw const SavingsMovementRejected('invalid_savings_account');
        }
        await confirmLocalBalanceSnapshot();
        event.completed.complete();
      } catch (error, stack) {
        event.completed.completeError(error, stack);
      }
    });

    on<AccountEventApplySavingsMovement>((event, emit) async {
      try {
        final movement = event.movement;
        if (!_appliedSavingsMovementIds.contains(movement.id)) {
          final debit = state.accountsList
              .where((account) => account.id == movement.debitId)
              .firstOrNull;
          final credit = state.accountsList
              .where((account) => account.id == movement.creditId)
              .firstOrNull;
          final amount = movement.amount;
          if (debit == null ||
              credit == null ||
              debit.id == credit.id ||
              debit.userId != movement.ownerId ||
              credit.userId != movement.ownerId ||
              debit.currency != movement.currency ||
              credit.currency != movement.currency ||
              debit.accountType == AccountType.gold ||
              credit.accountType == AccountType.gold ||
              (movement.delta > 0 ? credit.accountType : debit.accountType) !=
                  AccountType.saving ||
              !amount.isFinite ||
              amount <= 0 ||
              !debit.balance.isFinite ||
              !(credit.balance + amount).isFinite) {
            throw const SavingsMovementRejected('invalid_savings_accounts');
          }
          if (voiceBalanceHeld(debit.id) || voiceBalanceHeld(credit.id)) {
            throw const SavingsMovementRejected('account_has_pending_transfer');
          }
          final remaining = debit.balance - amount;
          if (remaining < -0.000000001) {
            throw const SavingsMovementRejected('insufficient_funds');
          }
          final fundedDebit = debit.copyWith(
            balance: remaining < 0 ? 0 : remaining,
            updatedAt: _nextRevision(debit.updatedAt),
            isSynced: false,
          );
          final fundedCredit = credit.copyWith(
            balance: credit.balance + amount,
            updatedAt: _nextRevision(credit.updatedAt),
            isSynced: false,
          );
          final accounts = [
            for (final account in state.accountsList)
              if (account.id == debit.id)
                fundedDebit
              else if (account.id == credit.id)
                fundedCredit
              else
                account,
          ];
          _appliedSavingsMovementIds.add(movement.id);
          emit(
            AccountStateSuccess(
              accountsList: accounts,
              netWorth: state.netWorth,
            ),
          );
          _notifyLowBalance(debit, fundedDebit);
          _syncToSharedPreferences(accounts);
        }
        await confirmLocalBalanceSnapshot();
        event.completed.complete();
      } catch (error, stack) {
        event.completed.completeError(error, stack);
      }
    });

    on<AccountEventCreateAccount>((event, emit) {
      try {
        final newAccount = event.model.copyWith(
          id: event.model.id.isEmpty ? const Uuid().v4() : event.model.id,
          userId: ledgerOwnerId,
          isSynced: false,
        );

        final isDuplicate = state.accountsList.any(
          (account) =>
              account.title.toLowerCase() == newAccount.title.toLowerCase() &&
              account.accountType == newAccount.accountType,
        );

        if (isDuplicate) return;

        List<AccountModel> updatedList;
        if (newAccount.isDefault) {
          updatedList = state.accountsList
              .map((a) => a.copyWith(isDefault: false))
              .toList();
          updatedList.add(newAccount);
        } else {
          updatedList = [...state.accountsList, newAccount];
        }

        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth + newAccount.initialBalance,
          ),
        );
        _syncToSharedPreferences(updatedList);
      } catch (e) {
        log('Failed to create new account: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to create new account: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventEditAccount>((event, emit) {
      try {
        final oldAccount = state.accountsList.firstWhere(
          (account) => account.id == event.model.id,
        );
        if (_accountMutationHeld(oldAccount.id)) {
          _reportHeldAccount(emit);
          return;
        }
        // The account editor may have opened before a manual or voice change.
        if (!event.expectedUpdatedAt.isAtSameMomentAs(oldAccount.updatedAt)) {
          _reportHeldAccount(emit);
          return;
        }
        final updatedAccount = event.model.copyWith(
          userId: oldAccount.userId,
          updatedAt: _nextRevision(oldAccount.updatedAt),
          isSynced: false,
        );
        final balanceDelta = updatedAccount.balance - oldAccount.balance;

        List<AccountModel> updatedList;
        if (updatedAccount.isDefault) {
          updatedList = state.accountsList.map((account) {
            if (account.id == updatedAccount.id) return updatedAccount;
            return account.copyWith(isDefault: false);
          }).toList();
        } else {
          updatedList = state.accountsList
              .map(
                (account) =>
                    account.id == updatedAccount.id ? updatedAccount : account,
              )
              .toList();
        }

        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth + balanceDelta,
          ),
        );
        _syncToSharedPreferences(updatedList);

        _notifyLowBalance(oldAccount, updatedAccount);
      } catch (e) {
        log('Failed to update account: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to update account: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventUpdateUpdatedAtField>((event, emit) {
      try {
        final updatedAccountId = event.accountId;
        if (_accountMutationHeld(updatedAccountId)) return;
        final updatedList = state.accountsList
            .map(
              (account) => account.id == updatedAccountId
                  ? account.copyWith(
                      updatedAt: event.updateDate.isAfter(account.updatedAt)
                          ? event.updateDate
                          : _nextRevision(account.updatedAt),
                      isSynced: false,
                    )
                  : account,
            )
            .toList();
        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth,
          ),
        );
        _syncToSharedPreferences(updatedList);
      } catch (e) {
        log('Failed to update account: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to update account: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventDeleteAccount>((event, emit) {
      try {
        if (_accountMutationHeld(event.accountId)) {
          _reportHeldAccount(emit);
          return;
        }
        final accountToDelete = state.accountsList.firstWhere(
          (account) => account.id == event.accountId,
        );
        if (!canDeleteAccount(accountToDelete)) return;
        final updatedList = state.accountsList
            .where((account) => account.id != event.accountId)
            .toList();
        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth - accountToDelete.balance,
          ),
        );
        _syncToSharedPreferences(updatedList);
      } catch (e) {
        log('Failed to delete account: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to delete account: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventUpdateBalance>((event, emit) async {
      final voice = event.voice;
      final trace = event.trace;
      final operation = voice?.id;
      final started = trace?.elapsedMs;
      try {
        final oldAccount = state.accountsList.firstWhere(
          (account) => account.id == event.accountId,
        );

        if (voice != null) {
          verifyVoiceAccountOwner(oldAccount, voice.userId);
          if (oldAccount.currency != voice.currency ||
              !(oldAccount.balance + event.amountDelta).isFinite) {
            throw const VoiceRecoveryConflict(
              'account_balance_or_currency_changed',
            );
          }
          if (hasVoiceBalance(voice.id)) {
            final marker = _appliedVoice[voice.id];
            if (marker == null ||
                marker.accountId != oldAccount.id ||
                marker.userId != voice.userId ||
                marker.currency != voice.currency ||
                marker.delta != event.amountDelta ||
                oldAccount.updatedAt.isBefore(marker.revision)) {
              throw const VoiceRecoveryConflict('unverified_applied_balance');
            }
            trace?.event(
              'Recovery',
              'balance.duplicate_prevented',
              operation: operation,
              reason: 'applied_operation_marker_exists',
            );
            event.localApplied?.complete();
            return;
          }
        }

        final updatedList = state.accountsList.map((account) {
          if (account.id == event.accountId) {
            return account.copyWith(
              balance: account.balance + event.amountDelta,
              updatedAt: _nextRevision(account.updatedAt),
              isSynced: false,
            );
          }
          return account;
        }).toList();

        final updatedAccount = updatedList.firstWhere(
          (account) => account.id == event.accountId,
        );

        if (voice != null) {
          _appliedVoice[voice.id] = (
            accountId: oldAccount.id,
            userId: voice.userId,
            currency: voice.currency,
            delta: event.amountDelta,
            revision: updatedAccount.updatedAt,
          );
        }
        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth + event.amountDelta,
          ),
        );
        _notifyLowBalance(oldAccount, updatedAccount);
        event.localApplied?.complete();
        trace?.event(
          'Persistence',
          'balance.applied',
          operation: operation,
          fields: () {
            final observed = state.accountsList
                .where((account) => account.id == event.accountId)
                .firstOrNull
                ?.balance;
            final expected = oldAccount.balance + event.amountDelta;
            return {
              'matches_expected': observed == expected,
              if (started != null) 'duration_ms': trace.elapsedMs! - started,
              if (trace.allowsFinancialDetails(operation)) ...{
                'before': VoiceDiagnostics.safeMoney(oldAccount.balance),
                'delta': VoiceDiagnostics.safeMoney(event.amountDelta),
                'expected': VoiceDiagnostics.safeMoney(expected),
                'after': observed == null
                    ? null
                    : VoiceDiagnostics.safeMoney(observed),
                'currency': VoiceDiagnostics.safeCurrency(
                  updatedAccount.currency,
                ),
              },
            };
          },
        );
        _syncToSharedPreferences(updatedList);
      } catch (e, stackTrace) {
        trace?.event(
          'Persistence',
          'balance.failed',
          operation: operation,
          level: VoiceLogLevel.error,
          error: e,
          stack: stackTrace,
          reason: 'balance_apply_failed',
        );
        final completion = event.localApplied;
        if (completion != null && !completion.isCompleted) {
          completion.completeError(e, stackTrace);
        }
        log('Failed to update account balance: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to update account balance: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventSetDefault>((event, emit) {
      try {
        final updatedList = state.accountsList.map((account) {
          final isDefault = account.id == event.accountId;
          if (account.isDefault == isDefault ||
              _accountMutationHeld(account.id)) {
            return account;
          }
          return account.copyWith(
            isDefault: isDefault,
            isSynced: false,
            updatedAt: _nextRevision(account.updatedAt),
          );
        }).toList();

        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth,
          ),
        );
        _syncToSharedPreferences(updatedList);
      } catch (e) {
        log('Failed to set default account: ${e.toString()}');
      }
    });

    on<AccountEventUpdateExpiry>((event, emit) {
      try {
        if (_accountMutationHeld(event.accountId)) {
          _reportHeldAccount(emit);
          return;
        }
        final updatedList = state.accountsList.map((account) {
          return account.id == event.accountId
              ? account.copyWith(
                  cardExpiryDate: event.newExpiry,
                  isSynced: false,
                  updatedAt: _nextRevision(account.updatedAt),
                )
              : account;
        }).toList();

        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth,
          ),
        );
        _syncToSharedPreferences(updatedList);
      } catch (e) {
        log('Failed to update expiry: ${e.toString()}');
      }
    });

    _settingsSubscription = settingsBloc.stream.listen(
      (_) => _reconcileAccountNotifications(),
    );
    _accountSubscription = stream.listen(
      (_) => _reconcileAccountNotifications(),
    );
    _reconcileAccountNotifications();
  }

  void _reconcileAccountNotifications() {
    final settings = settingsBloc.state.model;
    unawaited(
      _accountNotifications.reconcile(
        state.accountsList,
        expiryEnabled:
            settings.allNotificationsEnabled &&
            settings.cardExpiryRemindersEnabled,
        lowBalanceEnabled: settings.allNotificationsEnabled,
      ),
    );
  }

  void _notifyLowBalance(AccountModel previous, AccountModel current) {
    if (!settingsBloc.state.model.allNotificationsEnabled) return;
    unawaited(
      _accountNotifications.notifyLowBalance(
        previous,
        current,
        canNotify: () =>
            !isClosed &&
            settingsBloc.state.model.allNotificationsEnabled &&
            state.accountsList.any(
              (account) =>
                  account.id == current.id &&
                  account.lowBalanceAlertEnabled &&
                  account.lowBalanceAlertAmount ==
                      current.lowBalanceAlertAmount,
            ),
      ),
    );
  }

  void _syncToSharedPreferences(List<AccountModel> accounts) {
    final List<Map<String, dynamic>> mapList = accounts
        .map((acc) => acc.toMap())
        .toList();
    settingsBloc.add(SettingsEventSyncAccountsSnapshot(mapList));
  }

  @override
  AccountState? fromJson(Map<String, dynamic> json) {
    try {
      final list = json['accountsList'] as List<dynamic>? ?? const [];
      final storedNetWorth = (json['netWorth'] as num?)?.toDouble();
      final accounts = <String, AccountModel>{};
      for (final item in list) {
        final account = AccountModel.fromMap(item as Map<String, dynamic>);
        accounts[account.id] = account;
      }

      final savingsIds = json['appliedSavingsMovements'];
      if (savingsIds is List) {
        _appliedSavingsMovementIds.addAll(savingsIds.whereType<String>());
      }

      final voiceIds = json['appliedVoiceIds'];
      if (voiceIds is List) {
        _legacyAppliedIds.addAll(voiceIds.whereType<String>());
      }

      final applied = json['appliedVoiceBalances'];
      if (applied is Map) {
        for (final entry in applied.entries) {
          final value = entry.value as Map;
          _appliedVoice[entry.key as String] = (
            accountId: value['accountId'] as String,
            userId: value['userId'] as String,
            currency: value['currency'] as String,
            delta: (value['delta'] as num).toDouble(),
            revision: DateTime.parse(value['revision'] as String),
          );
        }
      }
      final retained = json['retainedVoiceAccounts'];
      var restoredSnapshot = false;
      if (retained is List) {
        for (final item in retained.whereType<Map>()) {
          final account = AccountModel.fromMap(Map<String, dynamic>.from(item));
          final visible = accounts[account.id];
          if (visible == null || _preferRetainedSnapshot(visible, account)) {
            accounts[account.id] = account;
            restoredSnapshot = true;
          }
        }
      }

      final accountsList = accounts.values.toList();
      _syncToSharedPreferences(accountsList);
      return AccountStateSuccess(
        accountsList: accountsList,
        netWorth: restoredSnapshot || storedNetWorth == null
            ? accountsList.fold(0.0, (sum, account) => sum + account.balance)
            : storedNetWorth,
      );
    } catch (e) {
      log('Error During Serialization: $e');
      return null;
    }
  }

  bool _preferRetainedSnapshot(AccountModel visible, AccountModel retained) {
    bool matchesAppliedBalances(AccountModel account) => _appliedVoice.values
        .where((marker) => marker.accountId == account.id)
        .every(
          (marker) =>
              marker.userId == account.userId &&
              marker.currency == account.currency &&
              !account.updatedAt.isBefore(marker.revision),
        );

    final visibleMatches = matchesAppliedBalances(visible);
    final retainedMatches = matchesAppliedBalances(retained);
    if (visibleMatches != retainedMatches) return retainedMatches;

    return retained.updatedAt.isAfter(visible.updatedAt);
  }

  /// Await the same local storage used by automatic hydration.
  Future<void> confirmLocalBalanceSnapshot() =>
      HydratedBloc.storage.write(storageToken, toJson(state));

  void _reportHeldAccount(Emitter<AccountState> emit) => emit(
    AccountStateError(
      message: 'Account changed or has an unfinished transaction.',
      accountsList: state.accountsList,
      netWorth: state.netWorth,
    ),
  );

  /// Called only after the transaction snapshot has durably published the ID.
  Future<void> releasePublishedVoiceBalance(
    TransactionModel tx, {
    VoiceTrace? trace,
  }) async {
    if (tx.userId != ledgerOwnerId) {
      throw const VoiceRecoveryConflict('account_owner_changed');
    }

    if (_markerCleanupInFlight.containsKey(tx.id) ||
        _legacyCleanupAccounts.containsKey(tx.id)) {
      throw const VoiceRecoveryConflict('cleanup_in_progress', temporary: true);
    }
    final marker = _appliedVoice[tx.id];
    final delta = tx.type == TransactionType.income
        ? tx.transactionAmount
        : -tx.transactionAmount;
    if (marker != null &&
        (marker.accountId != tx.accountId ||
            marker.userId != tx.userId ||
            marker.currency != tx.transactionCurrency ||
            marker.delta != delta)) {
      throw const VoiceRecoveryConflict('published_payload_conflict');
    }
    if (marker != null) {
      final account = state.accountsList
          .where((a) => a.id == marker.accountId)
          .firstOrNull;
      if (account == null ||
          account.currency != marker.currency ||
          account.userId != marker.userId ||
          account.updatedAt.isBefore(marker.revision)) {
        throw const VoiceRecoveryConflict(
          'published_balance_snapshot_unverified',
        );
      }
    }
    _appliedVoice.remove(tx.id);
    if (marker == null) {
      if (!_legacyAppliedIds.contains(tx.id)) return;

      final account = state.accountsList
          .where((account) => account.id == tx.accountId)
          .firstOrNull;
      if (_legacyAccounts[tx.id] != tx.accountId ||
          account == null ||
          account.userId != ledgerOwnerId ||
          account.currency != tx.transactionCurrency) {
        throw const VoiceRecoveryConflict(
          'published_balance_snapshot_unverified',
        );
      }

      _legacyAppliedIds.remove(tx.id);
      _legacyAccounts.remove(tx.id);
      _legacyCleanupAccounts[tx.id] = tx.accountId;
      try {
        await confirmLocalBalanceSnapshot();
      } catch (_) {
        _legacyAppliedIds.add(tx.id);
        _legacyAccounts[tx.id] = tx.accountId;
        rethrow;
      } finally {
        _legacyCleanupAccounts.remove(tx.id);
      }
      return;
    }
    _markerCleanupInFlight[tx.id] = marker;
    try {
      await confirmLocalBalanceSnapshot();
    } catch (_) {
      _appliedVoice[tx.id] = marker;
      rethrow;
    } finally {
      _markerCleanupInFlight.remove(tx.id);
    }
    trace?.event('Recovery', 'balance.marker_released', operation: tx.id);
  }

  @override
  Future<void> close() async {
    await _settingsSubscription.cancel();
    await _accountSubscription.cancel();
    await super.close();
  }

  @override
  Future<void> clear() {
    if (!hasVoiceBalanceHolds && _retainedAccounts.isEmpty) {
      return super.clear();
    }
    for (final account in state.accountsList.where(
      (a) => voiceBalanceHeld(a.id),
    )) {
      _retainedAccounts[account.id] = account;
    }
    return HydratedBloc.storage.write(
      storageToken,
      toJson(const AccountStateSuccess(accountsList: [], netWorth: 0)),
    );
  }

  @override
  Map<String, dynamic>? toJson(AccountState state) {
    return {
      'accountsList': state.accountsList
          .map((account) => account.toMap())
          .toList(),
      'netWorth': state.netWorth,
      if (_appliedSavingsMovementIds.isNotEmpty)
        'appliedSavingsMovements': _appliedSavingsMovementIds.toList(),
      if (_retainedAccounts.isNotEmpty)
        'retainedVoiceAccounts': _retainedAccounts.values
            .map((a) => a.toMap())
            .toList(),
      if (_legacyAppliedIds.isNotEmpty)
        'appliedVoiceIds': _legacyAppliedIds.toList(),
      if (_appliedVoice.isNotEmpty)
        'appliedVoiceBalances': {
          for (final entry in _appliedVoice.entries)
            entry.key: {
              'accountId': entry.value.accountId,
              'userId': entry.value.userId,
              'currency': entry.value.currency,
              'delta': entry.value.delta,
              'revision': entry.value.revision.toIso8601String(),
            },
        },
    };
  }
}
