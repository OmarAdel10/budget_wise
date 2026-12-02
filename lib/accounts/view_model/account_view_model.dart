import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';
import 'dart:developer';
import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/data/repositories/account_repository.dart';
import 'package:budget_wise/accounts/view_model/account_event.dart';
import 'package:budget_wise/accounts/view_model/account_state.dart';
import 'package:budget_wise/auth/data/repositories/auth_repository.dart';
import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/data/repositories/transaction_repository.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:uuid/uuid.dart';

class AccountBloc extends HydratedBloc<AccountEvent, AccountState> {
  final SettingsBloc settingsBloc;
  final AccountRepository accountRepo;
  final AuthRepository authRepository;
  final TransactionRepository transactionRepo;
  final _appliedVoiceIds = <String>{};

  AccountBloc({
    required this.settingsBloc,
    required this.accountRepo,
    required this.authRepository,
    required this.transactionRepo,
  }) : super(AccountStateInitial(accountsList: [], netWorth: 0)) {
    authRepository.authStateChanges.listen((user) {
      if (user != null && settingsBloc.state.model.hasLoggedIn) {
        add(const AccountEventFetchAll());
      }
    });

    on<AccountEventFetchAll>((event, emit) async {
      try {
        final remoteAccounts = await accountRepo.fetchAllAccounts();
        final localAccountsMap = {
          for (final acc in state.accountsList) acc.id: acc,
        };
        final updatedList = <AccountModel>[];

        for (final remoteItem in remoteAccounts) {
          final localItem = localAccountsMap[remoteItem.id];

          if (localItem == null) {
            updatedList.add(remoteItem);
          } else {
            if (remoteItem.updatedAt.isAfter(localItem.updatedAt)) {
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
          accountRepo
              .addAccount(newAccount)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: newAccount.id,
                    expectedUpdatedAt: newAccount.updatedAt,
                  ),
                ),
              )
              .catchError((e) {
                log('Cloud sync failed(create method): ${e.toString()}');
                emit(
                  AccountStateError(
                    message: 'Cloud sync failed: ${e.toString()}',
                    accountsList: state.accountsList,
                    netWorth: state.netWorth,
                  ),
                );
              });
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
        final updatedAccount = event.model;
        final oldAccount = state.accountsList.firstWhere(
          (account) => account.id == updatedAccount.id,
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

        if (settingsBloc.state.model.hasLoggedIn) {
          accountRepo
              .addAccount(updatedAccount)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: updatedAccount.id,
                    expectedUpdatedAt: updatedAccount.updatedAt,
                  ),
                ),
              )
              .catchError((e) {
                log('Cloud sync failed(update method): ${e.toString()}');
                emit(
                  AccountStateError(
                    message: 'Cloud sync failed: ${e.toString()}',
                    accountsList: state.accountsList,
                    netWorth: state.netWorth,
                  ),
                );
              });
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
        final updatedList = state.accountsList
            .map(
              (account) => account.id == updatedAccountId
                  ? account.copyWith(updatedAt: event.updateDate)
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
          accountRepo
              .updateAccountUpdatedAt(updatedAccountId, event.updateDate)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: updatedAccountId,
                    expectedUpdatedAt: event.updateDate,
                  ),
                ),
              )
              .catchError((e) {
                log('Cloud sync failed(update method): ${e.toString()}');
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
            .where((account) => account.isSynced == false)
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

    on<AccountEventUpdateBalance>((event, emit) {
      final voice = event.voice;
      final trace = event.trace;
      final operation = voice?.id;
      final started = trace?.elapsedMs;
      try {
        final oldAccount = state.accountsList.firstWhere(
          (account) => account.id == event.accountId,
        );

        if (voice != null) {
          final userId = authRepository.currentUser?.uid ?? '';
          if (voice.userId != userId ||
              oldAccount.userId.isNotEmpty && oldAccount.userId != userId ||
              oldAccount.currency != voice.currency ||
              !(oldAccount.balance + event.amountDelta).isFinite) {
            throw StateError('Account changed during voice confirmation');
          }
          if (_appliedVoiceIds.contains(voice.id)) {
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
              updatedAt: DateTime.now(),
              isSynced: voice == null ? account.isSynced : false,
            );
          }
          return account;
        }).toList();

        final updatedAccount = updatedList.firstWhere(
          (account) => account.id == event.accountId,
        );

        // Low Balance Alert logic
        if (updatedAccount.lowBalanceAlertEnabled) {
          if (oldAccount.balance > updatedAccount.lowBalanceAlertAmount &&
              updatedAccount.balance <= updatedAccount.lowBalanceAlertAmount) {
            NotificationRepository.instantNotification(
              channelId: 'low_balance_alerts',
              channelName: 'Low Balance Alerts',
              channelDescription: 'Alerts when account balance is low',
              id:
                  NotificationRepository.accountsRangeStart +
                  updatedAccount.id.hashCode.abs() % 1000,
              title: 'Low Balance Warning',
              body:
                  'Your account ${updatedAccount.title} balance has dropped below your threshold.',
              payload: 'nav_account_${updatedAccount.id}',
            );
          }
        }

        if (voice != null) _appliedVoiceIds.add(voice.id);
        emit(
          AccountStateSuccess(
            accountsList: updatedList,
            netWorth: state.netWorth + event.amountDelta,
          ),
        );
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

        if (settingsBloc.state.model.hasLoggedIn) {
          trace?.event(
            'Persistence',
            'balance.remote_sync_pending',
            operation: operation,
          );
          accountRepo
              .updateAccountBalance(
                updatedAccount.id,
                updatedAccount.balance,
                updatedAccount.updatedAt,
              )
              .then((_) {
                trace?.event(
                  'Persistence',
                  'balance.remote_sync_acknowledged',
                  operation: operation,
                );
                add(
                  AccountEventMarkSynced(
                    accountId: updatedAccount.id,
                    expectedUpdatedAt: updatedAccount.updatedAt,
                  ),
                );
              })
              .catchError((Object error, StackTrace stack) {
                trace?.event(
                  'Persistence',
                  'balance.remote_sync_failed',
                  operation: operation,
                  level: VoiceLogLevel.warning,
                  error: error,
                  stack: stack,
                  reason: 'normal_sync_retry',
                );
              });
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
        final pendingAccounts = state.accountsList
            .where(
              (account) =>
                  account.isSynced == false &&
                  accountRepo.authRepo.currentUser != null,
            )
            .toList();
        if (pendingAccounts.isEmpty) return;
        for (var account in pendingAccounts) {
          final accountWithUserId = account.copyWith(
            userId: accountRepo.authRepo.currentUser!.uid,
          );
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
            .where((a) => a.isSynced == false)
            .toList();
        if (pendingAccounts.isEmpty) return;
        for (var account in pendingAccounts) {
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
          return account.copyWith(isDefault: account.id == event.accountId);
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
          accountRepo
              .addAccount(newDefault)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: newDefault.id,
                    expectedUpdatedAt: newDefault.updatedAt,
                  ),
                ),
              );
          // Ideally, we'd also sync the one that was previously default but is no longer.
        }
      } catch (e) {
        log('Failed to set default account: ${e.toString()}');
      }
    });

    on<AccountEventUpdateExpiry>((event, emit) {
      try {
        final updatedList = state.accountsList.map((account) {
          return account.id == event.accountId
              ? account.copyWith(cardExpiryDate: event.newExpiry)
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
          accountRepo
              .addAccount(updated)
              .then(
                (_) => add(
                  AccountEventMarkSynced(
                    accountId: updated.id,
                    expectedUpdatedAt: updated.updatedAt,
                  ),
                ),
              );
        }
      } catch (e) {
        log('Failed to update expiry: ${e.toString()}');
      }
    });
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

      final voiceIds = json['appliedVoiceIds'];
      if (voiceIds is List) {
        _appliedVoiceIds.addAll(voiceIds.whereType<String>());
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

  /// The transaction snapshot records completion before retiring this marker.
  void forgetConfirmedVoiceBalance(String transactionId) {
    _appliedVoiceIds.remove(transactionId);
  }

  @override
  Map<String, dynamic>? toJson(AccountState state) {
    return {
      'accountsList': state.accountsList
          .map((account) => account.toMap())
          .toList(),
      'netWorth': state.netWorth,
      if (_appliedVoiceIds.isNotEmpty)
        'appliedVoiceIds': _appliedVoiceIds.toList(),
    };
  }
}
