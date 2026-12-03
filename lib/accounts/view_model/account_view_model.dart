import 'dart:async';
import 'dart:developer';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/data/repositories/account_repository.dart';
import 'package:budget_wise/accounts/data/services/account_services.dart';
import 'package:budget_wise/accounts/view_model/account_event.dart';
import 'package:budget_wise/accounts/view_model/account_state.dart';
import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';
import 'package:budget_wise/sst/data/service/voice_recovery_conflict.dart';
import 'package:budget_wise/auth/data/repositories/auth_repository.dart';
import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/data/repositories/transaction_repository.dart';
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
  final SettingsBloc settingsBloc;
  final AccountRepository accountRepo;
  final AuthRepository authRepository;
  final TransactionRepository transactionRepo;
  final _accountNotifications = AccountNotificationService();
  late final StreamSubscription<Object?> _authSubscription;
  late final StreamSubscription<Object?> _settingsSubscription;
  late final StreamSubscription<AccountState> _accountSubscription;
  final _appliedVoice = <String, AppliedVoiceBalance>{};
  final _legacyAppliedIds = <String>{};
  final _legacyAccounts = <String, String>{};
  final _retainedAccounts = <String, AccountModel>{};
  final _preparedAccounts = <String, ({String accountId, String owner})>{};
  final _legacyCleanupAccounts = <String, String>{};
  final _markerCleanupInFlight = <String, AppliedVoiceBalance>{};

  bool voiceBalanceHeld(String accountId) =>
      accountRepo.contributionInProgress(accountId) ||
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

  bool _belongsTo(AccountModel account, String owner) =>
      (account.userId.isEmpty || account.userId == owner) &&
      !_preparedAccounts.values.any(
        (hold) => hold.accountId == account.id && hold.owner != owner,
      ) &&
      ![
        ..._appliedVoice.values,
        ..._markerCleanupInFlight.values,
      ].any((hold) => hold.accountId == account.id && hold.userId != owner);

  void verifyVoiceAccountOwner(AccountModel account, String owner) {
    if (!_belongsTo(account, owner)) {
      throw const VoiceRecoveryConflict('account_owner_changed');
    }
    if (account.userId != owner) {
      throw const VoiceRecoveryConflict(
        'account_claim_pending',
        temporary: true,
      );
    }
    if (accountRepo.contributionInProgress(account.id)) {
      throw const VoiceRecoveryConflict(
        'account_contribution_in_progress',
        temporary: true,
      );
    }
  }

  Future<void> activateVoiceOwner(String owner) {
    final completed = Completer<void>();
    add(AccountEventActivateVoiceOwner(owner, completed));
    return completed.future;
  }

  Future<void> applyContribution(List<AccountModel> accounts) {
    final completed = Completer<void>();
    add(AccountEventApplyContribution(accounts, completed));
    return completed.future;
  }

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

  AccountBloc({
    required this.settingsBloc,
    required this.accountRepo,
    required this.authRepository,
    required this.transactionRepo,
  }) : super(AccountStateInitial(accountsList: [], netWorth: 0)) {
    accountRepo.hasUnpublishedBalance = voiceBalanceHeld;
    _authSubscription = authRepository.authStateChanges.listen((user) {
      _reconcileAccountNotifications();
      if (user != null && settingsBloc.state.model.hasLoggedIn) {
        add(const AccountEventFetchAll());
      }
    });

    on<AccountEventActivateVoiceOwner>((event, emit) {
      if ((authRepository.currentUser?.uid ?? '') == event.owner) {
        final accounts = <String, AccountModel>{};
        for (final account in state.accountsList) {
          if (_belongsTo(account, event.owner)) {
            accounts[account.id] = account;
          } else if (voiceBalanceHeld(account.id)) {
            _retainedAccounts[account.id] = account;
          }
        }
        for (final account in _retainedAccounts.values.toList()) {
          if (_belongsTo(account, event.owner)) {
            accounts.putIfAbsent(account.id, () => account);
            _retainedAccounts.remove(account.id);
          }
        }
        final list = accounts.values.toList();
        emit(
          AccountStateSuccess(
            accountsList: list,
            netWorth: list.fold(0.0, (sum, account) => sum + account.balance),
          ),
        );
        _syncToSharedPreferences(list);
      }
      event.completed.complete();
    });

    on<AccountEventApplyContribution>((event, emit) async {
      final owner = authRepository.currentUser?.uid;
      if (owner != null && event.accounts.every((a) => a.userId == owner)) {
        final changed = {
          for (final account in event.accounts) account.id: account,
        };
        for (final previous in state.accountsList) {
          final current = changed[previous.id];
          if (current != null) _notifyLowBalance(previous, current);
        }
        final accounts = [
          for (final account in state.accountsList)
            changed.remove(account.id) ?? account,
          ...changed.values,
        ];
        emit(
          AccountStateSuccess(
            accountsList: accounts,
            netWorth: accounts.fold(0.0, (sum, a) => sum + a.balance),
          ),
        );
        _syncToSharedPreferences(accounts);
        try {
          await confirmLocalBalanceSnapshot();
        } on Object catch (error, stack) {
          event.completed.completeError(error, stack);
          return;
        }
      }
      event.completed.complete();
    });

    on<AccountEventFetchAll>((event, emit) async {
      try {
        final owner = authRepository.currentUser?.uid;
        final baseline = {
          for (final account in state.accountsList) account.id: account,
        };
        final remoteAccounts = await accountRepo.fetchAllAccounts();
        if (authRepository.currentUser?.uid != owner) return;
        final localAccountsMap = {
          for (final acc in state.accountsList) acc.id: acc,
        };
        final updatedList = <AccountModel>[];

        for (final remote in remoteAccounts) {
          final remoteItem = remote.copyWith(isSynced: true);
          final localItem = localAccountsMap[remoteItem.id];

          if (localItem == null) {
            // A local deletion or identity change during this read wins.
            if (!baseline.containsKey(remoteItem.id) &&
                !voiceBalanceHeld(remoteItem.id)) {
              updatedList.add(remoteItem);
            }
          } else {
            if (!voiceBalanceHeld(localItem.id) &&
                identical(baseline[localItem.id], localItem) &&
                localItem.userId.isEmpty &&
                remoteItem.userId == owner &&
                localItem.updatedAt == remoteItem.updatedAt) {
              updatedList.add(
                localItem.copyWith(userId: owner, isSynced: true),
              );
            } else if (!voiceBalanceHeld(localItem.id) &&
                localItem.isSynced &&
                identical(baseline[localItem.id], localItem) &&
                remoteItem.updatedAt.isAfter(localItem.updatedAt)) {
              updatedList.add(remoteItem);
            } else {
              updatedList.add(localItem);
            }
          }
          localAccountsMap.remove(remoteItem.id);
        }
        updatedList.addAll(localAccountsMap.values);
        final double netWorth = updatedList.fold<double>(
          0.0,
          (previousValue, element) => previousValue + element.balance,
        );
        emit(
          AccountStateSuccess(accountsList: updatedList, netWorth: netWorth),
        );
        _syncToSharedPreferences(updatedList);
      } catch (e) {
        log('Failed to fetch accounts: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to fetch accounts: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventCreateAccount>((event, emit) {
      final user = accountRepo.authRepo.currentUser;
      try {
        final newAccount = event.model.copyWith(
          id: event.model.id.isEmpty ? const Uuid().v4() : event.model.id,
          userId: user != null ? user.uid : '',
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
        if (settingsBloc.state.model.hasLoggedIn) {
          _syncAccount(newAccount);
          if (newAccount.initialBalance != 0) {
            _createBalanceAdjustmentTransaction(
              accountId: newAccount.id,
              userId: newAccount.userId,
              amount: newAccount.initialBalance,
              currency: newAccount.currency,
            );
          }
        }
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
        if (oldAccount.userId.isNotEmpty &&
            oldAccount.userId != authRepository.currentUser?.uid) {
          return;
        }
        if (voiceBalanceHeld(oldAccount.id)) {
          _reportHeldAccount(emit);
          return;
        }
        // The account editor may have opened before a manual or voice change.
        if (!event.expectedUpdatedAt.isAtSameMomentAs(oldAccount.updatedAt)) {
          _reportHeldAccount(emit);
          return;
        }
        final updatedAccount = event.model.copyWith(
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
        if (settingsBloc.state.model.hasLoggedIn) {
          _syncAccount(updatedAccount);
          if (balanceDelta != 0) {
            _createBalanceAdjustmentTransaction(
              accountId: updatedAccount.id,
              userId: updatedAccount.userId,
              amount: balanceDelta,
              currency: updatedAccount.currency,
            );
          }
        }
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
        if (voiceBalanceHeld(updatedAccountId)) return;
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

        if (settingsBloc.state.model.hasLoggedIn) {
          _syncAccount(
            updatedList.firstWhere((account) => account.id == updatedAccountId),
          );
        }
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
        if (voiceBalanceHeld(event.accountId)) {
          _reportHeldAccount(emit);
          return;
        }
        final accountToDelete = state.accountsList.firstWhere(
          (account) => account.id == event.accountId,
        );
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

        if (settingsBloc.state.model.hasLoggedIn) {
          accountRepo.deleteAccount(event.accountId).catchError((e) {
            log('Cloud sync failed(delete method): ${e.toString()}');
            emit(
              AccountStateError(
                message: 'Cloud sync failed: ${e.toString()}',
                accountsList: state.accountsList,
                netWorth: state.netWorth,
              ),
            );
          });
        }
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

    on<AccountEventMarkSynced>((event, emit) {
      try {
        final updatedList = state.accountsList
            .map(
              (account) =>
                  account.id == event.accountId &&
                      !voiceBalanceHeld(account.id) &&
                      (account.userId.isEmpty ||
                          account.userId == authRepository.currentUser?.uid) &&
                      account.updatedAt == event.expectedUpdatedAt
                  ? account.copyWith(isSynced: true)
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
        log('Failed to mark account synced: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to mark account synced: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventSyncUnsynced>((event, emit) async {
      try {
        final unSynced = state.accountsList
            .where(
              (account) => !account.isSynced && !voiceBalanceHeld(account.id),
            )
            .toList();
        if (unSynced.isEmpty) return;

        final synced = unSynced
            .map(
              (unSyncedAccount) => accountRepo
                  .addAccount(unSyncedAccount)
                  .then(
                    (e) => add(
                      AccountEventMarkSynced(
                        accountId: unSyncedAccount.id,
                        expectedUpdatedAt: unSyncedAccount.updatedAt,
                      ),
                    ),
                  )
                  .catchError((e) {
                    log('Cloud sync failed(delete method): ${e.toString()}');
                    emit(
                      AccountStateError(
                        message: 'Cloud sync failed: ${e.toString()}',
                        accountsList: state.accountsList,
                        netWorth: state.netWorth,
                      ),
                    );
                  }),
            )
            .toList();
        await Future.wait(synced);
      } catch (e) {
        log('Failed to sync the unsynced account: ${e.toString()}');
        emit(
          AccountStateError(
            message: 'Failed to sync the unsynced account: ${e.toString()}',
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
        final owner = authRepository.currentUser?.uid ?? '';
        var contribution = accountRepo.waitForContribution(event.accountId);
        while (contribution != null) {
          await contribution;
          contribution = accountRepo.waitForContribution(event.accountId);
        }
        if ((authRepository.currentUser?.uid ?? '') != owner) {
          throw const VoiceRecoveryConflict(
            'authentication_changed',
            temporary: true,
          );
        }
        final oldAccount = state.accountsList.firstWhere(
          (account) => account.id == event.accountId,
        );

        if ((oldAccount.userId.isNotEmpty && oldAccount.userId != owner) ||
            _preparedAccounts.values.any(
              (hold) => hold.accountId == oldAccount.id && hold.owner != owner,
            ) ||
            _appliedVoice.values.any(
              (hold) => hold.accountId == oldAccount.id && hold.userId != owner,
            )) {
          throw const VoiceRecoveryConflict('different_account_owner');
        }
        if (voice != null) {
          if (voice.userId != owner) {
            throw const VoiceRecoveryConflict(
              'authentication_changed',
              temporary: true,
            );
          }
          if (oldAccount.currency != voice.currency ||
              !(oldAccount.balance + event.amountDelta).isFinite) {
            throw const VoiceRecoveryConflict(
              'account_balance_or_currency_changed',
            );
          }
          final userId = owner;
          if (hasVoiceBalance(voice.id)) {
            final marker = _appliedVoice[voice.id];
            if (marker == null ||
                marker.accountId != oldAccount.id ||
                marker.userId != userId ||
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

        if (voice != null || voiceBalanceHeld(updatedAccount.id)) {
          trace?.event(
            'Persistence',
            'balance.remote_sync_deferred',
            operation: operation,
            reason: 'local_publication_pending',
          );
        } else if (settingsBloc.state.model.hasLoggedIn) {
          _syncAccount(updatedAccount);
        }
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

    on<AccountEventSyncPendingOnLogin>((event, emit) async {
      try {
        final owner = accountRepo.authRepo.currentUser?.uid;
        if (owner == null) return;
        final claimed = state.accountsList
            .map(
              (account) =>
                  account.userId.isEmpty && !voiceBalanceHeld(account.id)
                  ? account.copyWith(userId: owner, isSynced: false)
                  : account,
            )
            .toList();
        emit(
          AccountStateSuccess(accountsList: claimed, netWorth: state.netWorth),
        );
        final pendingAccounts = state.accountsList
            .where(
              (account) =>
                  !account.isSynced &&
                  !voiceBalanceHeld(account.id) &&
                  (account.userId.isEmpty ||
                      account.userId == authRepository.currentUser?.uid) &&
                  accountRepo.authRepo.currentUser != null,
            )
            .toList();
        if (pendingAccounts.isEmpty) return;
        for (final account in pendingAccounts) {
          if (accountRepo.authRepo.currentUser?.uid != owner) {
            return;
          }
          if (!_currentSnapshot(account)) continue;
          final accountWithUserId = account.copyWith(userId: owner);
          await accountRepo
              .addAccount(accountWithUserId)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: accountWithUserId.id,
                    expectedUpdatedAt: accountWithUserId.updatedAt,
                  ),
                ),
              )
              .catchError((e) {
                log('Failed to sync account ${account.id} on login: $e');
              });
        }
        _syncToSharedPreferences(state.accountsList);
      } catch (e) {
        emit(
          AccountStateError(
            message: 'Sync on login failed: ${e.toString()}',
            accountsList: state.accountsList,
            netWorth: state.netWorth,
          ),
        );
      }
    });

    on<AccountEventCheckAndSyncPending>((event, emit) async {
      try {
        if (accountRepo.authRepo.currentUser == null) return;

        final pendingAccounts = state.accountsList
            .where((a) => !a.isSynced && !voiceBalanceHeld(a.id))
            .toList();
        if (pendingAccounts.isEmpty) return;
        for (final account in pendingAccounts) {
          if (!_currentSnapshot(account)) continue;
          await accountRepo
              .addAccount(account)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: account.id,
                    expectedUpdatedAt: account.updatedAt,
                  ),
                ),
              )
              .catchError((e) {
                log('Failed to sync account ${account.id}: $e');
              });
        }
        _syncToSharedPreferences(state.accountsList);
      } catch (e) {
        emit(
          AccountStateError(
            message: 'Check and sync failed: ${e.toString()}',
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
          if (account.isDefault == isDefault || voiceBalanceHeld(account.id)) {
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

        if (settingsBloc.state.model.hasLoggedIn) {
          final newDefault = updatedList.firstWhere(
            (a) => a.id == event.accountId,
          );
          if (voiceBalanceHeld(newDefault.id)) return;
          _syncAccount(newDefault);
          // Ideally, we'd also sync the one that was previously default but is no longer.
        }
      } catch (e) {
        log('Failed to set default account: ${e.toString()}');
      }
    });

    on<AccountEventUpdateExpiry>((event, emit) {
      try {
        if (voiceBalanceHeld(event.accountId)) {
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

        if (settingsBloc.state.model.hasLoggedIn) {
          final updated = updatedList.firstWhere(
            (a) => a.id == event.accountId,
          );
          _syncAccount(updated);
        }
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
    final owner = authRepository.currentUser?.uid ?? '';
    unawaited(
      _accountNotifications.reconcile(
        state.accountsList.where((account) => _belongsTo(account, owner)),
        expiryEnabled:
            settings.allNotificationsEnabled &&
            settings.cardExpiryRemindersEnabled,
        lowBalanceEnabled: settings.allNotificationsEnabled,
      ),
    );
  }

  void _notifyLowBalance(AccountModel previous, AccountModel current) {
    if (!settingsBloc.state.model.allNotificationsEnabled) return;
    final owner = authRepository.currentUser?.uid ?? '';
    unawaited(
      _accountNotifications.notifyLowBalance(
        previous,
        current,
        canNotify: () =>
            !isClosed &&
            settingsBloc.state.model.allNotificationsEnabled &&
            (authRepository.currentUser?.uid ?? '') == owner &&
            state.accountsList.any(
              (account) =>
                  account.id == current.id &&
                  _belongsTo(account, owner) &&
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
      final List<dynamic>? list = json['accountsList'];
      final netWorth = json['netWorth'];

      if (list == null || netWorth == null) {
        return const AccountStateSuccess(accountsList: [], netWorth: 0);
      }
      final List<AccountModel> accountsList = list
          .map((e) => AccountModel.fromMap(e))
          .toList();

      final retained = json['retainedVoiceAccounts'];
      if (retained is List) {
        for (final item in retained.whereType<Map>()) {
          final account = AccountModel.fromMap(Map<String, dynamic>.from(item));
          _retainedAccounts[account.id] = account;
        }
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
      // Ensure SharedPreferences is updated after loading from Hydrated storage
      _syncToSharedPreferences(accountsList);

      return AccountStateSuccess(
        accountsList: accountsList,
        netWorth: netWorth,
      );
    } catch (e) {
      log('Error During Serialization: $e');
      return null;
    }
  }

  void _createBalanceAdjustmentTransaction({
    required String accountId,
    required String userId,
    required double amount,
    required String currency,
  }) {
    final isIncome = amount > 0;
    final transaction = TransactionModel(
      id: const Uuid().v4(),
      userId: userId,
      type: isIncome ? TransactionType.income : TransactionType.expense,
      description: 'Initial balance adjustment',
      transactionAmount: amount.abs(),
      transactionCurrency: currency,
      categoryId: SystemCategoryIds.balanceAdjustment,
      accountId: accountId,
      transactionDate: DateTime.now(),
      transactionNotes: null,
      isSynced: false,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    try {
      transactionRepo.addTransaction(transaction);
    } catch (e) {
      log('Failed to create balance adjustment transaction: $e');
    }
  }

  /// Await the same local storage used by automatic hydration.
  Future<void> confirmLocalBalanceSnapshot() =>
      HydratedBloc.storage.write(storageToken, toJson(state));

  bool _currentSnapshot(AccountModel account) =>
      !voiceBalanceHeld(account.id) &&
      state.accountsList.any(
        (current) =>
            current.id == account.id && current.updatedAt == account.updatedAt,
      );

  void _syncAccount(
    AccountModel account, {
    VoiceTrace? trace,
    String? operation,
  }) {
    if (account.userId.isEmpty ||
        authRepository.currentUser?.uid != account.userId ||
        !_currentSnapshot(account)) {
      return;
    }
    trace?.event(
      'Persistence',
      'balance.remote_sync_eligible',
      operation: operation,
    );
    unawaited(
      accountRepo
          .addAccount(account)
          .then((_) {
            if (!isClosed &&
                authRepository.currentUser?.uid == account.userId) {
              add(
                AccountEventMarkSynced(
                  accountId: account.id,
                  expectedUpdatedAt: account.updatedAt,
                ),
              );
              trace?.event(
                'Persistence',
                'balance.remote_sync_acknowledged',
                operation: operation,
              );
            }
          })
          .catchError((Object error, StackTrace stack) {
            trace?.event(
              'Persistence',
              'balance.remote_sync_deferred',
              operation: operation,
              reason: error is AccountPublishDeferred
                  ? 'local_publication_pending'
                  : 'normal_sync_retry',
              error: error,
              stack: stack,
              level: VoiceLogLevel.warning,
            );
          }),
    );
  }

  void _reportHeldAccount(Emitter<AccountState> emit) => emit(
    AccountStateError(
      message: 'Account changed or has an unfinished voice transaction.',
      accountsList: state.accountsList,
      netWorth: state.netWorth,
    ),
  );

  /// Called only after the transaction snapshot has durably published the ID.
  Future<void> releasePublishedVoiceBalance(
    TransactionModel tx, {
    VoiceTrace? trace,
  }) async {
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
          account.userId.isNotEmpty && account.userId != marker.userId ||
          account.updatedAt.isBefore(marker.revision)) {
        throw const VoiceRecoveryConflict(
          'published_balance_snapshot_unverified',
        );
      }
    }
    _appliedVoice.remove(tx.id);
    if (marker == null) {
      if (!_legacyAppliedIds.remove(tx.id)) return;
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
    final account = state.accountsList
        .where((a) => a.id == marker.accountId)
        .firstOrNull;
    if (account != null && settingsBloc.state.model.hasLoggedIn) {
      _syncAccount(account, trace: trace, operation: tx.id);
    }
  }

  @override
  Future<void> close() async {
    await _authSubscription.cancel();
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
