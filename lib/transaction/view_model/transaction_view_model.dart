import 'package:budget_wise/accounts/view_model/account_state.dart';
import 'package:budget_wise/sst/data/service/voice_recovery_conflict.dart';
import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';

import 'dart:async';
import 'dart:developer';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/accounts/view_model/account_event.dart';
import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/category/data/constants/system_category_ids.dart';
import 'package:budget_wise/category/view_model/category_event.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/auth/data/repositories/auth_repository.dart';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:budget_wise/transaction/data/models/transaction_extensions.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/data/repositories/transaction_repository.dart';
import 'package:budget_wise/transaction/view_model/transaction_event.dart';
import 'package:budget_wise/transaction/view_model/transaction_state.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:flutter/foundation.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:budget_wise/transaction/data/models/sms_draft_model.dart';

class TransactionBloc extends HydratedBloc<TransactionEvent, TransactionState> {
  final SettingsBloc settingsBloc;
  final AccountBloc accountBloc;
  final CategoryBloc categoryBloc;
  final TransactionRepository transactionRepository;
  final AuthRepository authRepository;

  // Persisted beside the transaction to recover an interrupted balance update.
  final _retainedVoiceTransactions = <String, TransactionModel>{};
  final _pendingVoiceTransactions = <String, TransactionModel>{};
  final _voiceSavesInFlight = <String>{};
  final _voiceConflicts = <String, String>{};
  final _voiceRecoveryUpdates = StreamController<void>.broadcast();
  late final StreamSubscription<dynamic> _voiceAuthSubscription;

  Stream<void> get voiceRecoveryUpdates => _voiceRecoveryUpdates.stream;
  Iterable<TransactionModel> get _ownedRecoveryTransactions sync* {
    final owner = authRepository.currentUser?.uid ?? '';
    yield* _pendingVoiceTransactions.values.where((tx) => tx.userId == owner);
    yield* state.transactionsList.where(
      (tx) =>
          tx.userId == owner &&
          !_pendingVoiceTransactions.containsKey(tx.id) &&
          accountBloc.hasVoiceBalance(tx.id),
    );
  }

  int get voiceRecoveryPending => _ownedRecoveryTransactions.length;
  int get voiceRecoveryConflicts =>
      _ownedRecoveryTransactions
          .where((tx) => _voiceConflicts.containsKey(tx.id))
          .length +
      (accountBloc.hasUnboundLegacyVoiceBalance ? 1 : 0);

  bool get guestVoiceRecoveryPending =>
      authRepository.currentUser != null &&
      (_pendingVoiceTransactions.values.any((tx) => tx.userId.isEmpty) ||
          _retainedVoiceTransactions.values.any((tx) => tx.userId.isEmpty));

  List<TransactionModel> get voiceRecoveryRecords =>
      _ownedRecoveryTransactions.toList();

  bool _canSyncTransaction(TransactionModel tx) =>
      !_pendingVoiceTransactions.containsKey(tx.id) &&
      !_voiceSavesInFlight.contains(tx.id) &&
      !accountBloc.hasVoiceBalance(tx.id);

  void _notifyRecovery() {
    if (!_voiceRecoveryUpdates.isClosed) _voiceRecoveryUpdates.add(null);
  }

  TransactionBloc({
    required this.settingsBloc,
    required this.accountBloc,
    required this.categoryBloc,
    required this.transactionRepository,
    required this.authRepository,
  }) : super(TransactionState.initial()) {
    if (state.transactionsList.isNotEmpty) {
      categoryBloc.add(
        CategoryEventRefreshTotals(transactions: state.transactionsList),
      );
    }

    for (final tx in _pendingVoiceTransactions.values) {
      accountBloc.holdPreparedVoiceBalance(tx);
    }
    accountBloc.bindLegacyVoiceBalances([
      ..._pendingVoiceTransactions.values,
      ...state.transactionsList,
      ..._retainedVoiceTransactions.values,
    ]);
    on<TransactionEventActivateVoiceOwner>((event, emit) async {
      await accountBloc.activateVoiceOwner(event.owner);
      if ((authRepository.currentUser?.uid ?? '') != event.owner) return;
      final transactions = <String, TransactionModel>{};
      for (final tx in state.transactionsList) {
        if (tx.userId == event.owner ||
            tx.userId.isEmpty && !accountBloc.hasVoiceBalance(tx.id)) {
          transactions[tx.id] = tx;
        } else if (accountBloc.hasVoiceBalance(tx.id)) {
          _retainedVoiceTransactions[tx.id] = tx;
        }
      }
      for (final tx in _retainedVoiceTransactions.values.toList()) {
        if (tx.userId == event.owner) {
          transactions.putIfAbsent(tx.id, () => tx);
          _retainedVoiceTransactions.remove(tx.id);
        }
      }
      final list = transactions.values.toList();
      _emitUpdatedState(emit, state.copyWith(transactionsList: list));
      categoryBloc.add(CategoryEventRefreshTotals(transactions: list));
      _notifyRecovery();
      _resumeVoiceSaves(event.owner);
      if (event.owner.isNotEmpty && settingsBloc.state.model.hasLoggedIn) {
        add(const TransactionEventFetchAll());
      }
    });
    _voiceAuthSubscription = authRepository.authStateChanges.listen((user) {
      if (!isClosed) add(TransactionEventActivateVoiceOwner(user?.uid ?? ''));
    });
    on<TransactionEventCreateTransaction>((event, emit) async {
      final completion = event.localCompletion;
      final voice = completion != null;
      final transactionId = event.transaction.id;
      final trace = event.trace;
      final started = trace?.elapsedMs;
      var checkpoint = 'validation';
      void record(
        String name, {
        String component = 'Persistence',
        VoiceLogFields Function()? fields,
      }) {
        trace?.event(component, name, operation: transactionId, fields: fields);
      }

      record('create.received');
      if (voice && !_voiceSavesInFlight.add(transactionId)) {
        record('duplicate.prevented');
        completion.completeError(StateError('Transaction is already saving'));
        return;
      }
      try {
        final userId = authRepository.currentUser?.uid ?? '';
        final existing = voice
            ? state.transactionsList
                  .where((t) => t.id == transactionId)
                  .firstOrNull
            : null;
        final pending = _pendingVoiceTransactions[transactionId];
        final previous = pending ?? existing;
        record(
          'existing.lookup',
          component: 'Recovery',
          fields: () => {
            'visible': existing != null,
            'prepared': pending != null,
          },
        );
        if (voice) {
          if (event.transaction.userId != userId) {
            throw const VoiceRecoveryConflict(
              'authentication_changed',
              temporary: true,
            );
          }
          if (pending != null &&
              accountBloc.hasLegacyVoiceBalance(transactionId)) {
            throw const VoiceRecoveryConflict(
              'legacy_balance_snapshot_unverified',
            );
          }
          if (pending != null || existing == null) {
            _validateVoiceTransaction(
              event.transaction,
              userId,
              checkCategory: previous == null,
              trace: trace,
            );
          }
          if (previous != null) {
            final submitted = event.transaction.toMap();
            if (previous.toMap().entries.any(
              (entry) =>
                  entry.key != 'isSynced' &&
                  submitted[entry.key] != entry.value,
            )) {
              record('duplicate.payload_mismatch', component: 'Recovery');
              throw const VoiceRecoveryConflict(
                'conflicting_transaction_payload',
              );
            }
          }
          if (pending == null && existing != null) {
            record('duplicate.acknowledged_existing', component: 'Recovery');
            await _releasePublishedBalance(existing, trace);
            completion.complete();
            return;
          }
        }
        final newTransaction =
            previous ??
            event.transaction.copyWith(
              id: transactionId.isEmpty ? const Uuid().v4() : transactionId,
              userId: userId,
              isSynced: false,
            );
        if (voice) {
          // Keep the prepared transaction outside the visible list until its
          // account delta has been durably recorded.
          checkpoint = 'prepare_transaction';
          record(
            'prepare.started',
            component: 'Recovery',
            fields: () => {'retry': pending != null},
          );
          final prepareStarted = trace?.elapsedMs;
          _pendingVoiceTransactions[transactionId] = newTransaction;
          accountBloc.holdPreparedVoiceBalance(newTransaction);
          _notifyRecovery();
          await HydratedBloc.storage.write(storageToken, toJson(state));
          record(
            'prepare.persisted',
            component: 'Recovery',
            fields: () => {
              if (prepareStarted != null)
                'duration_ms': trace!.elapsedMs! - prepareStarted,
            },
          );
        } else {
          _insertCreatedTransaction(newTransaction, emit);
        }

        final amount =
            event.convertedAmount ?? newTransaction.transactionAmount;
        if (newTransaction.type == TransactionType.transfer) {
          if (newTransaction.accountId.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: newTransaction.accountId,
                amountDelta: -amount,
              ),
            );
          }
          if (newTransaction.toAccountId?.isNotEmpty ?? false) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: newTransaction.toAccountId!,
                amountDelta: amount,
              ),
            );
          }
        } else if (newTransaction.accountId.isNotEmpty) {
          final applied = voice ? Completer<void>() : null;
          checkpoint = 'apply_balance';
          record('balance.requested');
          accountBloc.add(
            AccountEventUpdateBalance(
              accountId: newTransaction.accountId,
              amountDelta: newTransaction.type == TransactionType.income
                  ? amount
                  : -amount,
              localApplied: applied,
              trace: trace,
              voice: !voice
                  ? null
                  : (
                      id: transactionId,
                      userId: userId,
                      currency: newTransaction.transactionCurrency,
                    ),
            ),
          );
          if (applied != null) {
            await applied.future;
            record('balance.state_acknowledged');
          }
        }

        if (voice) {
          // HydratedBloc emits synchronously, but its auto-write is asynchronous.
          // Await ordered writes to the existing store before reporting completion.
          checkpoint = 'persist_balance';
          final balanceWriteStarted = trace?.elapsedMs;
          record('balance.snapshot_started');
          await accountBloc.confirmLocalBalanceSnapshot();
          if ((authRepository.currentUser?.uid ?? '') != userId) {
            throw const VoiceRecoveryConflict(
              'authentication_changed',
              temporary: true,
            );
          }
          record(
            'balance.snapshot_persisted',
            fields: () => {
              if (balanceWriteStarted != null)
                'duration_ms': trace!.elapsedMs! - balanceWriteStarted,
            },
          );
          checkpoint = 'publish_transaction';
          _pendingVoiceTransactions.remove(transactionId);
          final conflict = _voiceConflicts.remove(transactionId);
          try {
            if (existing == null) {
              _insertCreatedTransaction(newTransaction, emit);
              record('transaction.visible_categories_queued');
            }
            final writeStarted = trace?.elapsedMs;
            record('transaction.snapshot_started');
            await HydratedBloc.storage.write(storageToken, toJson(state));
            record(
              'transaction.snapshot_persisted',
              fields: () => {
                if (writeStarted != null)
                  'duration_ms': trace!.elapsedMs! - writeStarted,
              },
            );
          } catch (_) {
            _pendingVoiceTransactions[transactionId] = newTransaction;
            if (conflict != null) _voiceConflicts[transactionId] = conflict;
            record('checkpoint.retained', component: 'Recovery');
            rethrow;
          }
          accountBloc.releasePreparedVoiceBalance(transactionId);
          await _releasePublishedBalance(newTransaction, trace);
          _notifyRecovery();
          completion.complete();
          record(
            'local_save.acknowledged',
            fields: () => {
              if (started != null) 'duration_ms': trace!.elapsedMs! - started,
            },
          );
        }

        if (existing == null || voice && !newTransaction.isSynced) {
          // The local write has acknowledged. Remove the transient hold
          // immediately before dispatching an independent remote set.
          if (voice) _voiceSavesInFlight.remove(transactionId);
          _syncCreatedTransaction(newTransaction, trace: trace);
          record('budget.check_requested');
          _checkBudgetLimit(
            transaction: newTransaction,
            updatedList: state.transactionsList,
            toastCallback: event.toastCallback,
          );
        }
      } catch (error, stackTrace) {
        if (voice && _pendingVoiceTransactions.containsKey(transactionId)) {
          if (error is VoiceRecoveryConflict && !error.temporary) {
            _voiceConflicts[transactionId] = error.code;
            try {
              await HydratedBloc.storage.write(storageToken, toJson(state));
            } on Object catch (storageError, storageStack) {
              trace?.event(
                'Recovery',
                'conflict.persistence_failed',
                operation: transactionId,
                level: VoiceLogLevel.error,
                error: storageError,
                stack: storageStack,
              );
            }
          }
          _notifyRecovery();
        }
        trace?.event(
          'Persistence',
          'create.failed',
          level: VoiceLogLevel.error,
          operation: transactionId,
          reason: error is VoiceRecoveryConflict ? error.code : checkpoint,
          error: error,
          stack: stackTrace,
          fields: () => {
            'recovery_pending': _pendingVoiceTransactions.containsKey(
              transactionId,
            ),
            'recoverable': error is VoiceRecoveryConflict
                ? error.temporary
                : checkpoint != 'validation',
          },
        );
        if (completion != null && !completion.isCompleted) {
          completion.completeError(error, stackTrace);
        } else if (!voice) {
          emit(
            state.copyWith(
              errorMessage: 'Local storage failed: ${error.toString()}',
            ),
          );
        }
      } finally {
        if (voice) _voiceSavesInFlight.remove(transactionId);
      }
    });

    on<TransactionEventCreateTransfer>((event, emit) async {
      try {
        final userId = authRepository.currentUser?.uid ?? '';
        final groupId = const Uuid().v4();
        final now = DateTime.now();
        final categoryId =
            event.categoryId ?? SystemCategoryIds.accountTransfer;

        final expenseLeg = TransactionModel(
          id: const Uuid().v4(),
          userId: userId,
          type: TransactionType.expense,
          description: event.fromDescription,
          transactionAmount: event.amount,
          transactionCurrency: event.fromCurrency,
          categoryId: categoryId,
          accountId: event.fromAccountId,
          toAccountId: event.toAccountId,
          transferGroupId: groupId,
          transactionDate: event.transactionDate,
          transactionNotes: event.transactionNotes,
          isSynced: false,
          createdAt: now,
          updatedAt: now,
        );

        final incomeLeg = TransactionModel(
          id: const Uuid().v4(),
          userId: userId,
          type: TransactionType.income,
          description: event.toDescription,
          transactionAmount: event.destinationAmount,
          transactionCurrency: event.destinationCurrency,
          categoryId: categoryId,
          accountId: event.toAccountId,
          transferGroupId: groupId,
          transactionDate: event.transactionDate,
          transactionNotes: event.transactionNotes,
          isSynced: false,
          createdAt: now,
          updatedAt: now,
        );

        final newTransactions = [expenseLeg, incomeLeg];
        final updatedList = [...newTransactions, ...state.transactionsList];

        _emitUpdatedState(
          emit,
          state.copyWith(transactionsList: updatedList, errorMessage: null),
        );
        categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));

        accountBloc.add(
          AccountEventUpdateBalance(
            accountId: event.fromAccountId,
            amountDelta: -event.amount,
          ),
        );
        accountBloc.add(
          AccountEventUpdateBalance(
            accountId: event.toAccountId,
            amountDelta: event.destinationAmount,
          ),
        );

        if (settingsBloc.state.model.hasLoggedIn &&
            authRepository.currentUser != null) {
          for (final tx in newTransactions) {
            transactionRepository
                .addTransaction(tx)
                .then((_) {
                  add(TransactionEventMarkSynced(transactionId: tx.id));
                })
                .catchError((e) {
                  log('Cloud sync failed: $e');
                });
          }
        }
      } catch (e) {
        emit(
          state.copyWith(
            errorMessage: 'Transfer creation failed: ${e.toString()}',
          ),
        );
      }
    });

    on<TransactionEventUpdateTransaction>((event, emit) async {
      if (_voiceSavesInFlight.contains(event.transaction.id) ||
          _pendingVoiceTransactions.containsKey(event.transaction.id) ||
          accountBloc.hasVoiceBalance(event.transaction.id)) {
        return;
      }
      try {
        final updatedTransaction = event.transaction.copyWith(isSynced: false);
        final oldTransaction = state.transactionsList.firstWhere(
          (t) => t.id == updatedTransaction.id,
        );

        if (SystemCategoryIds.isBalanceAdjustment(oldTransaction.categoryId) &&
            updatedTransaction.transactionAmount !=
                oldTransaction.transactionAmount) {
          emit(
            state.copyWith(
              errorMessage: 'Cannot change amount of balance adjustment',
            ),
          );
          return;
        }

        final updatedList = state.transactionsList.map((transaction) {
          return transaction.id == updatedTransaction.id
              ? updatedTransaction
              : transaction;
        }).toList();

        _emitUpdatedState(
          emit,
          state.copyWith(transactionsList: updatedList, errorMessage: null),
        );
        categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));

        // Update Account Balance
        // 1. Reverse old transaction effect
        if (oldTransaction.type == TransactionType.transfer) {
          if (oldTransaction.accountId.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: oldTransaction.accountId,
                amountDelta: oldTransaction.transactionAmount,
              ),
            );
          }
          if (oldTransaction.toAccountId != null &&
              oldTransaction.toAccountId!.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: oldTransaction.toAccountId!,
                amountDelta: -oldTransaction.transactionAmount,
              ),
            );
          }
        } else {
          final reversalDelta = oldTransaction.type == TransactionType.income
              ? -oldTransaction.transactionAmount
              : oldTransaction.transactionAmount;
          if (oldTransaction.accountId.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: oldTransaction.accountId,
                amountDelta: reversalDelta,
              ),
            );
          }
        }

        // 2. Apply new transaction effect
        final newAmountForAccount =
            event.convertedAmount ?? updatedTransaction.transactionAmount;
        if (updatedTransaction.type == TransactionType.transfer) {
          if (updatedTransaction.accountId.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: updatedTransaction.accountId,
                amountDelta: -newAmountForAccount,
              ),
            );
          }
          if (updatedTransaction.toAccountId != null &&
              updatedTransaction.toAccountId!.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: updatedTransaction.toAccountId!,
                amountDelta: newAmountForAccount,
              ),
            );
          }
        } else {
          final newAmountDelta =
              updatedTransaction.type == TransactionType.income
              ? newAmountForAccount
              : -newAmountForAccount;
          if (updatedTransaction.accountId.isNotEmpty) {
            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: updatedTransaction.accountId,
                amountDelta: newAmountDelta,
              ),
            );
          }
        }

        if (settingsBloc.state.model.hasLoggedIn &&
            authRepository.currentUser != null) {
          transactionRepository
              .addTransaction(updatedTransaction)
              .then((_) {
                add(
                  TransactionEventMarkSynced(
                    transactionId: updatedTransaction.id,
                  ),
                );
              })
              .catchError((e) {
                emit(
                  state.copyWith(
                    errorMessage: 'Cloud sync failed: ${e.toString()}',
                  ),
                );
              });
        }

        // Budget Warning Alert logic
        _checkBudgetLimit(
          transaction: updatedTransaction,
          updatedList: updatedList,
          toastCallback: event.toastCallback,
          previousTransaction: oldTransaction,
        );
      } catch (e) {
        emit(
          state.copyWith(errorMessage: 'Local update failed: ${e.toString()}'),
        );
      }
    });

    on<TransactionEventMarkSynced>((event, emit) async {
      try {
        final updatedList = state.transactionsList.map((transaction) {
          if (transaction.id == event.transactionId &&
              _canSyncTransaction(transaction) &&
              (event.expectedUpdatedAt == null ||
                  transaction.updatedAt == event.expectedUpdatedAt) &&
              (event.owner == null ||
                  authRepository.currentUser?.uid == event.owner)) {
            return transaction.copyWith(
              isSynced: true,
              userId: transaction.userId.isEmpty ? event.owner : null,
            );
          }
          return transaction;
        }).toList();
        _emitUpdatedState(
          emit,
          state.copyWith(transactionsList: updatedList, errorMessage: null),
        );
        categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));
      } catch (e) {
        emit(
          state.copyWith(
            errorMessage: 'Marking as synced failed: ${e.toString()}',
          ),
        );
      }
    });

    on<TransactionEventFetchAll>((event, emit) async {
      try {
        final owner = authRepository.currentUser?.uid;
        final baseline = {for (final tx in state.transactionsList) tx.id: tx};
        final remoteTransactions = await transactionRepository
            .fetchAllTransactions();
        if (authRepository.currentUser?.uid != owner) return;

        final localTransactionsMap = {
          for (final t in state.transactionsList) t.id: t,
        };

        final updatedList = <TransactionModel>[];

        for (final remote in remoteTransactions) {
          final remoteItem = remote.copyWith(isSynced: true);
          final localItem = localTransactionsMap[remoteItem.id];
          if (!_canSyncTransaction(remoteItem)) continue;

          if (localItem == null) {
            if (!baseline.containsKey(remoteItem.id)) {
              updatedList.add(remoteItem);
            }
          } else {
            if (localItem.isSynced &&
                identical(baseline[localItem.id], localItem) &&
                remoteItem.updatedAt.isAfter(localItem.updatedAt)) {
              updatedList.add(remoteItem);
            } else {
              updatedList.add(localItem);
            }
            localTransactionsMap.remove(remoteItem.id);
          }
        }
        updatedList.addAll(localTransactionsMap.values);

        updatedList.sort(
          (a, b) => b.transactionDate.compareTo(a.transactionDate),
        );

        _emitUpdatedState(
          emit,
          state.copyWith(transactionsList: updatedList, errorMessage: null),
        );
        categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));
      } catch (e) {
        emit(
          state.copyWith(
            errorMessage: 'Failed to fetch transactions: ${e.toString()}',
          ),
        );
      }
    });

    on<TransactionEventDeleteTransaction>((event, emit) async {
      if (_voiceSavesInFlight.contains(event.transactionId) ||
          _pendingVoiceTransactions.containsKey(event.transactionId) ||
          accountBloc.hasVoiceBalance(event.transactionId)) {
        return;
      }
      try {
        final transactionToDelete = state.transactionsList.firstWhere(
          (t) => t.id == event.transactionId,
        );

        final idsToDelete = <String>{event.transactionId};
        if (transactionToDelete.isTransferLeg &&
            transactionToDelete.transferGroupId != null) {
          for (final t in state.transactionsList) {
            if (t.transferGroupId == transactionToDelete.transferGroupId &&
                t.id != event.transactionId) {
              idsToDelete.add(t.id);
            }
          }
        }

        final removedTransactions = state.transactionsList
            .where((t) => idsToDelete.contains(t.id))
            .toList();

        final updatedList = state.transactionsList
            .where((t) => !idsToDelete.contains(t.id))
            .toList();

        _emitUpdatedState(
          emit,
          state.copyWith(transactionsList: updatedList, errorMessage: null),
        );
        categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));

        // Reverse Account Balance (skip for balance_adjustment only)
        if (!transactionToDelete.isBalanceAdjustment) {
          if (transactionToDelete.type == TransactionType.transfer) {
            if (transactionToDelete.accountId.isNotEmpty) {
              accountBloc.add(
                AccountEventUpdateBalance(
                  accountId: transactionToDelete.accountId,
                  amountDelta: transactionToDelete.transactionAmount,
                ),
              );
            }
            if (transactionToDelete.toAccountId != null &&
                transactionToDelete.toAccountId!.isNotEmpty) {
              accountBloc.add(
                AccountEventUpdateBalance(
                  accountId: transactionToDelete.toAccountId!,
                  amountDelta: -transactionToDelete.transactionAmount,
                ),
              );
            }
          } else {
            final reversalDelta =
                transactionToDelete.type == TransactionType.income
                ? -transactionToDelete.transactionAmount
                : transactionToDelete.transactionAmount;

            accountBloc.add(
              AccountEventUpdateBalance(
                accountId: transactionToDelete.accountId,
                amountDelta: reversalDelta,
              ),
            );
          }
        }

        if (settingsBloc.state.model.hasLoggedIn &&
            authRepository.currentUser != null) {
          for (final id in idsToDelete) {
            await transactionRepository.deleteTransaction(id).catchError((e) {
              final restoredList = [
                ...removedTransactions,
                ...state.transactionsList,
              ];
              emit(
                state.copyWith(
                  transactionsList: restoredList,
                  errorMessage: 'Cloud delete failed. Will retry on next sync.',
                ),
              );
              categoryBloc.add(
                CategoryEventRefreshTotals(transactions: restoredList),
              );
              log('Failed to delete transaction $id: $e');
            });
          }
        }
      } catch (e) {
        emit(state.copyWith(errorMessage: 'Delete failed: ${e.toString()}'));
      }
    });

    on<TransactionEventSyncPendingOnLogin>((event, emit) async {
      try {
        final pendingTransactions = state.transactionsList
            .where(
              (transaction) =>
                  transaction.isSynced == false &&
                  _canSyncTransaction(transaction) &&
                  (transaction.userId.isEmpty ||
                      transaction.userId == authRepository.currentUser?.uid) &&
                  authRepository.currentUser != null,
            )
            .toList();
        if (pendingTransactions.isEmpty) return;
        final owner = authRepository.currentUser?.uid;
        for (final transaction in pendingTransactions) {
          if (owner == null || authRepository.currentUser?.uid != owner) return;
          if (!_canSyncTransaction(transaction) ||
              !state.transactionsList.any((tx) => identical(tx, transaction))) {
            continue;
          }
          final transactionWithUserId = transaction.copyWith(userId: owner);
          await transactionRepository
              .addTransaction(transactionWithUserId)
              .then(
                (_) => add(
                  TransactionEventMarkSynced(
                    transactionId: transactionWithUserId.id,
                    expectedUpdatedAt: transactionWithUserId.updatedAt,
                    owner: owner,
                  ),
                ),
              )
              .catchError((e) {
                log(
                  'Failed to sync transaction ${transaction.id} on login: $e',
                );
              });
        }
      } catch (e) {
        emit(
          state.copyWith(errorMessage: 'Sync on login failed: ${e.toString()}'),
        );
      }
    });

    on<TransactionEventCheckAndSyncPending>((event, emit) async {
      _resumeVoiceSaves(authRepository.currentUser?.uid ?? '');
      try {
        if (authRepository.currentUser == null) return;

        final pendingTransactions = state.transactionsList
            .where(
              (t) =>
                  t.isSynced == false &&
                  _canSyncTransaction(t) &&
                  t.userId == authRepository.currentUser?.uid,
            )
            .toList();
        if (pendingTransactions.isEmpty) return;
        for (final transaction in pendingTransactions) {
          if (authRepository.currentUser?.uid != transaction.userId ||
              !_canSyncTransaction(transaction) ||
              !state.transactionsList.any((tx) => identical(tx, transaction))) {
            continue;
          }
          await transactionRepository
              .addTransaction(transaction)
              .then(
                (_) => add(
                  TransactionEventMarkSynced(
                    transactionId: transaction.id,
                    expectedUpdatedAt: transaction.updatedAt,
                    owner: transaction.userId,
                  ),
                ),
              )
              .catchError((e) {
                log('Failed to sync transaction ${transaction.id}: $e');
              });
        }
      } catch (e) {
        emit(
          state.copyWith(
            errorMessage: 'Check and sync failed: ${e.toString()}',
          ),
        );
      }
    });

    on<TransactionEventAddSmsDraft>((event, emit) {
      // Check for duplicates based on sender, body, and timestamp
      final bool isDuplicate = state.pendingSmsTransactions.any(
        (existing) =>
            existing.sender == event.smsDraft.sender &&
            existing.body == event.smsDraft.body &&
            existing.timestamp == event.smsDraft.timestamp,
      );

      if (isDuplicate) {
        log("Duplicate SMS draft ignored: ${event.smsDraft.sender}");
        return;
      }

      final newDraft = event.smsDraft.copyWith(
        id: (event.smsDraft.id.isEmpty) ? const Uuid().v4() : event.smsDraft.id,
      );

      final updatedDrafts = [newDraft, ...state.pendingSmsTransactions];
      emit(state.copyWith(pendingSmsTransactions: updatedDrafts));
    });

    on<TransactionEventConfirmSmsDraft>((event, emit) async {
      final updatedDrafts = state.pendingSmsTransactions
          .where((draft) => draft.id != event.smsDraftId)
          .toList();

      emit(
        state.copyWith(
          pendingSmsTransactions: updatedDrafts,
          errorMessage: null,
        ),
      );

      // Delegate creation to TransactionEventCreateTransaction
      add(
        TransactionEventCreateTransaction(
          event.transaction,
          toastCallback: event.toastCallback,
        ),
      );
    });

    on<TransactionEventDeclineSmsDraft>((event, emit) {
      final updatedDrafts = state.pendingSmsTransactions
          .where((draft) => draft.id != event.smsDraftId)
          .toList();
      emit(state.copyWith(pendingSmsTransactions: updatedDrafts));
    });

    on<TransactionEventUpdateSmsDraft>((event, emit) {
      final updatedDrafts = state.pendingSmsTransactions.map((draft) {
        return draft.id == event.updatedDraft.id ? event.updatedDraft : draft;
      }).toList();
      emit(state.copyWith(pendingSmsTransactions: updatedDrafts));
    });

    on<TransactionEventSelectAccount>((event, emit) {
      final newState = _calculateAccountDetails(
        accountId: event.accountId,
        transactions: state.transactionsList,
        currentState: state,
      );
      emit(newState.copyWith(selectedAccountId: event.accountId));
    });

    on<TransactionEventBulkCreate>((event, emit) async {
      try {
        final userId = authRepository.currentUser?.uid ?? '';
        if (event.transactions.isEmpty) {
          event.completer?.complete();
          return;
        }

        final List<TransactionModel> newTransactions = [];

        for (var tx in event.transactions) {
          if (!_canSyncTransaction(tx)) {
            throw StateError(
              'Transaction has an unfinished voice confirmation',
            );
          }
          newTransactions.add(
            tx.copyWith(
              id: tx.id.isEmpty ? const Uuid().v4() : tx.id,
              userId: userId,
              isSynced: false,
            ),
          );
        }

        final updatedList = [...newTransactions, ...state.transactionsList];

        _emitUpdatedState(
          emit,
          state.copyWith(transactionsList: updatedList, errorMessage: null),
        );
        categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));

        // Update Account Balances in Bulk
        final Map<String, double> balanceChanges = {};
        for (var tx in newTransactions) {
          if (tx.accountId.isNotEmpty) {
            final delta = tx.type == TransactionType.income
                ? tx.transactionAmount
                : -tx.transactionAmount;
            balanceChanges[tx.accountId] =
                (balanceChanges[tx.accountId] ?? 0.0) + delta;
          }
        }

        balanceChanges.forEach((accountId, delta) {
          accountBloc.add(
            AccountEventUpdateBalance(accountId: accountId, amountDelta: delta),
          );
        });

        if (settingsBloc.state.model.hasLoggedIn &&
            authRepository.currentUser != null) {
          final syncedTransactions = newTransactions
              .map((transaction) => transaction.copyWith(isSynced: true))
              .toList();
          await transactionRepository.bulkAddTransactions(syncedTransactions);
          // Mark all as synced
          final syncedIds = syncedTransactions.map((t) => t.id).toSet();
          final listAfterSync = state.transactionsList.map((t) {
            if (syncedIds.contains(t.id)) {
              return t.copyWith(isSynced: true);
            }
            return t;
          }).toList();
          _emitUpdatedState(
            emit,
            state.copyWith(transactionsList: listAfterSync),
          );
          categoryBloc.add(
            CategoryEventRefreshTotals(transactions: listAfterSync),
          );
        }

        event.completer?.complete();
      } catch (e) {
        event.completer?.completeError(e);
        emit(
          state.copyWith(errorMessage: 'Bulk import failed: ${e.toString()}'),
        );
      }
    });

    on<TransactionEventLoadBackgroundDrafts>((event, emit) async {
      emit(state.copyWith(isProcessingBackgroundDrafts: true));
      try {
        final SharedPreferences prefs = await SharedPreferences.getInstance();
        final List<String>? draftsJson = prefs.getStringList(
          'pending_background_drafts',
        );

        if (draftsJson != null && draftsJson.isNotEmpty) {
          await prefs.remove('pending_background_drafts');

          final List<SmsDraftModel> newDrafts = draftsJson
              .map((jsonStr) => SmsDraftModel.fromJson(jsonStr))
              .toList();

          // Merge with existing pending transactions, avoiding duplicates
          final currentPending = List<SmsDraftModel>.from(
            state.pendingSmsTransactions,
          );
          for (final draft in newDrafts) {
            if (!currentPending.any((existing) => existing.id == draft.id)) {
              currentPending.insert(0, draft);
            }
          }

          emit(
            state.copyWith(
              pendingSmsTransactions: currentPending,
              isProcessingBackgroundDrafts: false,
            ),
          );
        } else {
          emit(state.copyWith(isProcessingBackgroundDrafts: false));
        }
      } catch (e) {
        log("Error loading background drafts in BLoC: $e");
        emit(state.copyWith(isProcessingBackgroundDrafts: false));
      }
    });
  }

  void retryVoiceRecovery() =>
      _resumeVoiceSaves(authRepository.currentUser?.uid ?? '', explicit: true);

  Future<void> _releasePublishedBalance(
    TransactionModel transaction,
    VoiceTrace? trace,
  ) async {
    try {
      await accountBloc.releasePublishedVoiceBalance(transaction, trace: trace);
      if (_voiceConflicts.remove(transaction.id) != null) {
        await HydratedBloc.storage.write(storageToken, toJson(state));
      }
      trace?.event('Recovery', 'checkpoint.cleared', operation: transaction.id);
    } on Object catch (error, stack) {
      if (error is VoiceRecoveryConflict && !error.temporary) {
        _voiceConflicts[transaction.id] = error.code;
        try {
          await HydratedBloc.storage.write(storageToken, toJson(state));
        } on Object catch (storageError, storageStack) {
          trace?.event(
            'Recovery',
            'conflict.persistence_failed',
            operation: transaction.id,
            error: storageError,
            stack: storageStack,
            level: VoiceLogLevel.error,
            reason: 'publish_transaction',
          );
        }
        _notifyRecovery();
      }

      trace?.event(
        'Recovery',
        'checkpoint.cleanup_deferred',
        operation: transaction.id,
        error: error,
        stack: stack,
        level: VoiceLogLevel.warning,
        reason: error is VoiceRecoveryConflict
            ? error.code
            : 'account_snapshot_write_failed',
      );
    }
  }

  void _resumeVoiceSaves(String userId, {bool explicit = false}) {
    final readyForCleanup = state.transactionsList.where(
      (tx) =>
          tx.userId == userId &&
          !_pendingVoiceTransactions.containsKey(tx.id) &&
          !_voiceSavesInFlight.contains(tx.id) &&
          accountBloc.hasVoiceBalance(tx.id) &&
          (explicit || !_voiceConflicts.containsKey(tx.id)),
    );
    for (final tx in readyForCleanup.toList()) {
      final trace = VoiceDiagnostics.session('recovery');
      unawaited(
        _releasePublishedBalance(tx, trace).then((_) {
          _syncCreatedTransaction(tx, trace: trace);
          _notifyRecovery();
        }),
      );
    }
    for (final transaction
        in _pendingVoiceTransactions.values
            .where(
              (tx) =>
                  !_voiceSavesInFlight.contains(tx.id) &&
                  tx.userId == userId &&
                  (explicit || !_voiceConflicts.containsKey(tx.id)),
            )
            .toList()) {
      final trace = VoiceDiagnostics.session('recovery')
        ?..suppressAllFinancialDetails = true;
      trace?.event(
        'Recovery',
        'interrupted_save.detected',
        operation: transaction.id,
        reason: 'prepared_transaction_for_current_session',
      );
      unawaited(
        confirmVoiceTransaction(
              transaction,
              trace: trace,
              onBudgetExceeded: () {},
            )
            .then((_) {
              trace?.event(
                'Recovery',
                'retry.completed',
                operation: transaction.id,
              );
            })
            .catchError((Object error, StackTrace stack) {
              trace?.event(
                'Recovery',
                'retry.failed',
                operation: transaction.id,
                level: VoiceLogLevel.error,
                error: error,
                stack: stack,
                reason: 'interrupted_confirmation_still_pending',
              );
            }),
      );
    }
  }

  TransactionState _calculateAccountDetails({
    required String? accountId,
    required List<TransactionModel> transactions,
    required TransactionState currentState,
  }) {
    if (accountId == null || accountId.isEmpty) {
      return currentState.copyWith(
        recentTransactions: [],
        currentAccountBalance: 0.0,
      );
    }

    final accountTransactions = transactions
        .where((t) => t.accountId == accountId)
        .toList();

    final recent = accountTransactions.take(5).toList();

    final balance = accountTransactions.fold<double>(0.0, (sum, t) {
      return sum +
          (t.type == TransactionType.income
              ? t.transactionAmount
              : -t.transactionAmount);
    });

    DateTime? lastUpdated;
    if (accountTransactions.isNotEmpty) {
      lastUpdated = accountTransactions
          .map((t) => t.updatedAt)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }

    return currentState.copyWith(
      recentTransactions: recent,
      currentAccountBalance: balance,
      lastAccountUpdatedAt: lastUpdated,
    );
  }

  void _emitUpdatedState(
    Emitter<TransactionState> emit,
    TransactionState newState,
  ) {
    final stateWithDetails = _calculateAccountDetails(
      accountId: newState.selectedAccountId,
      transactions: newState.transactionsList,
      currentState: newState,
    );
    emit(stateWithDetails);
  }

  void _insertCreatedTransaction(
    TransactionModel transaction,
    Emitter<TransactionState> emit,
  ) {
    final updatedList = [transaction, ...state.transactionsList];
    _emitUpdatedState(
      emit,
      state.copyWith(transactionsList: updatedList, errorMessage: null),
    );
    categoryBloc.add(CategoryEventRefreshTotals(transactions: updatedList));
  }

  bool hasPendingVoiceTransaction(String id) =>
      _pendingVoiceTransactions.containsKey(id) ||
      state.transactionsList.any((transaction) => transaction.id == id);

  /// Retrieves the exact draft retained by an interrupted durable create.
  TransactionModel? pendingDurableTransaction(String id) =>
      _pendingVoiceTransactions[id];

  Future<void> confirmVoiceTransaction(
    TransactionModel transaction, {
    required VoidCallback onBudgetExceeded,
    VoiceTrace? trace,
  }) => confirmDurableTransaction(
    transaction,
    onBudgetExceeded: onBudgetExceeded,
    trace: trace,
  );

  /// Uses the ordinary create event with an acknowledgement from local storage.
  Future<void> confirmDurableTransaction(
    TransactionModel transaction, {
    required VoidCallback onBudgetExceeded,
    VoiceTrace? trace,
  }) {
    final completion = Completer<void>();
    add(
      TransactionEventCreateTransaction(
        transaction,
        localCompletion: completion,
        trace: trace,
        toastCallback: onBudgetExceeded,
      ),
    );
    return completion.future;
  }

  void _validateVoiceTransaction(
    TransactionModel transaction,
    String userId, {
    required bool checkCategory,
    VoiceTrace? trace,
  }) {
    final account = accountBloc.state.accountsList
        .where((a) => a.id == transaction.accountId)
        .firstOrNull;
    final category = categoryBloc.state.categoriesList
        .where((c) => c.id == transaction.categoryId)
        .firstOrNull;
    trace?.event(
      'Persistence',
      'validation.started',
      operation: transaction.id,
      fields: () => {
        'account_exists': account != null,
        'category_exists': category != null,
        'currency_matches':
            account?.currency == transaction.transactionCurrency,
        'type': transaction.type.name,
        'check_category': checkCategory,
      },
    );
    if (transaction.userId != userId) {
      throw const VoiceRecoveryConflict(
        'authentication_changed',
        temporary: true,
      );
    }
    if (account == null) {
      if (accountBloc.state is AccountStateInitial) {
        throw const VoiceRecoveryConflict(
          'account_state_unavailable',
          temporary: true,
        );
      }
      throw const VoiceRecoveryConflict('account_missing');
    }
    accountBloc.verifyVoiceAccountOwner(account, userId);
    if (account.currency != transaction.transactionCurrency) {
      throw const VoiceRecoveryConflict('account_currency_changed');
    }
    if (transaction.id.isEmpty ||
        transaction.type == TransactionType.transfer ||
        transaction.toAccountId != null ||
        !transaction.transactionAmount.isFinite ||
        transaction.transactionAmount <= 0 ||
        account.accountType == AccountType.gold ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(transaction.transactionCurrency) ||
        checkCategory &&
            (category == null ||
                (category.userId.isNotEmpty && category.userId != userId) ||
                category.type != transaction.type ||
                category.isSystem ||
                SystemCategoryIds.isSystem(category.id)) ||
        transaction.transactionDate.year < 1900 ||
        transaction.transactionDate.isAfter(DateTime.now())) {
      throw const VoiceRecoveryConflict(
        'invalid_transaction_payload_or_category',
      );
    }
    trace?.event(
      'Persistence',
      'validation.accepted',
      operation: transaction.id,
    );
  }

  void _syncCreatedTransaction(
    TransactionModel transaction, {
    VoiceTrace? trace,
  }) {
    if (!_canSyncTransaction(transaction) ||
        !settingsBloc.state.model.hasLoggedIn ||
        authRepository.currentUser?.uid != transaction.userId) {
      trace?.event(
        'Persistence',
        'remote_sync.deferred',
        operation: transaction.id,
        reason: !_canSyncTransaction(transaction)
            ? 'local_recovery_pending'
            : 'no_current_authenticated_owner',
      );
      return;
    }
    trace?.event(
      'Persistence',
      'remote_sync.pending',
      operation: transaction.id,
    );
    unawaited(
      transactionRepository
          .addTransaction(transaction)
          .then((_) {
            if (!isClosed &&
                authRepository.currentUser?.uid == transaction.userId) {
              add(
                TransactionEventMarkSynced(
                  transactionId: transaction.id,
                  expectedUpdatedAt: transaction.updatedAt,
                  owner: transaction.userId,
                ),
              );
              trace?.event(
                'Persistence',
                'remote_sync.acknowledged',
                operation: transaction.id,
              );
            }
          })
          .catchError((Object error, StackTrace stack) {
            trace?.event(
              'Persistence',
              'remote_sync.failed',
              operation: transaction.id,
              level: VoiceLogLevel.warning,
              error: error,
              stack: stack,
              reason: 'retry_via_normal_sync',
            );
          }),
    );
  }

  void _checkBudgetLimit({
    required TransactionModel transaction,
    required List<TransactionModel> updatedList,
    required VoidCallback toastCallback,
    TransactionModel? previousTransaction,
  }) {
    try {
      final settings = settingsBloc.state.model;
      if (!settings.allNotificationsEnabled ||
          !settings.categoryBudgetNotificationsEnabled) {
        return;
      }
      final category = categoryBloc.state.categoriesList
          .where((c) => c.id == transaction.categoryId)
          .firstOrNull;
      final limit = category?.budgetAmount;
      if (category == null ||
          !category.hasBudgetAmount ||
          limit == null ||
          limit <= 0) {
        return;
      }
      final now = DateTime.now();
      bool countsTowardBudget(TransactionModel item) =>
          item.categoryId == category.id &&
          item.type == TransactionType.expense &&
          !item.isSystemTransaction &&
          !item.isTransferLeg &&
          item.transactionCurrency == settings.defaultCurrency &&
          item.transactionDate.month == now.month &&
          item.transactionDate.year == now.year;

      if (!countsTowardBudget(transaction)) return;
      final total = updatedList
          .where(countsTowardBudget)
          .fold(0.0, (sum, item) => sum + item.transactionAmount);
      if (total < limit) return;
      toastCallback();
      final previousAmount =
          previousTransaction != null && countsTowardBudget(previousTransaction)
          ? previousTransaction.transactionAmount
          : 0.0;
      if (total - transaction.transactionAmount + previousAmount >= limit) {
        return;
      }
      const start = NotificationRepository.categoriesRangeStart;
      const slots = NotificationRepository.categoriesRangeEnd - start + 1;
      unawaited(
        NotificationRepository.instantNotification(
          channelId: 'category_budgets',
          channelName: 'Category Budget Alerts',
          channelDescription:
              'Alerts when category spending reaches its budget',
          id: start + category.id.hashCode % slots,
          title: 'Category budget reached',
          body: '${category.categoryTitle} has reached its monthly budget.',
          payload: 'nav_category_${category.id}',
        ),
      );
    } catch (e) {
      log('Failed to check budget warning: $e');
    }
  }

  @override
  TransactionState? fromJson(Map<String, dynamic> json) {
    try {
      final parsed = TransactionState.fromMap(json);
      final conflicts = json['voiceRecoveryConflicts'];
      if (conflicts is Map) {
        _voiceConflicts.addAll(Map<String, String>.from(conflicts));
      }
      final retained = json['retainedVoiceTransactions'];
      if (retained is List) {
        for (final item in retained.whereType<Map>()) {
          final tx = TransactionModel.fromMap(Map<String, dynamic>.from(item));
          _retainedVoiceTransactions[tx.id] = tx;
        }
      }
      final pending = json['pendingVoiceTransactions'];
      if (pending is List) {
        for (final record in pending.whereType<Map>()) {
          final transaction = TransactionModel.fromMap(
            Map<String, dynamic>.from(record),
          );
          if (transaction.id.isNotEmpty) {
            _pendingVoiceTransactions[transaction.id] = transaction;
          }
        }
      }
      return parsed;
    } catch (e) {
      log('Error During Deserialization: $e'); // Corrected log message
      return null;
    }
  }

  @override
  Future<void> clear() {
    if (_pendingVoiceTransactions.isEmpty &&
        _retainedVoiceTransactions.isEmpty &&
        !accountBloc.hasVoiceBalanceHolds &&
        _voiceSavesInFlight.isEmpty) {
      return super.clear();
    }
    for (final tx in state.transactionsList) {
      if (accountBloc.hasVoiceBalance(tx.id) ||
          _voiceSavesInFlight.contains(tx.id)) {
        _retainedVoiceTransactions[tx.id] = tx;
      }
    }
    return HydratedBloc.storage.write(
      storageToken,
      toJson(TransactionState.initial()),
    );
  }

  @override
  Future<void> close() async {
    await _voiceAuthSubscription.cancel();
    await super.close();
    await _voiceRecoveryUpdates.close();
  }

  @override
  Map<String, dynamic>? toJson(TransactionState state) {
    return {
      ...state.toMap(),
      if (_retainedVoiceTransactions.isNotEmpty)
        'retainedVoiceTransactions': _retainedVoiceTransactions.values
            .map((tx) => tx.toMap())
            .toList(),
      if (_voiceConflicts.isNotEmpty)
        'voiceRecoveryConflicts': Map.of(_voiceConflicts),
      if (_pendingVoiceTransactions.isNotEmpty)
        'pendingVoiceTransactions': _pendingVoiceTransactions.values
            .map((transaction) => transaction.toMap())
            .toList(),
    };
  }
}
