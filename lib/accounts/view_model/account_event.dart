import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';
import 'dart:async';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:equatable/equatable.dart';

sealed class AccountEvent extends Equatable {
  const AccountEvent();

  @override
  List<Object> get props => [];
}

class AccountEventFetchAll extends AccountEvent {
  const AccountEventFetchAll();

  @override
  List<Object> get props => [];
}

class AccountEventCreateAccount extends AccountEvent {
  final AccountModel model;
  const AccountEventCreateAccount({required this.model});

  @override
  List<Object> get props => [model];
}

class AccountEventEditAccount extends AccountEvent {
  final AccountModel model;
  final DateTime expectedUpdatedAt;
  const AccountEventEditAccount({
    required this.model,
    required this.expectedUpdatedAt,
  });

  @override
  List<Object> get props => [model, expectedUpdatedAt];
}

class AccountEventUpdateUpdatedAtField extends AccountEvent {
  final String accountId;
  final DateTime updateDate;
  const AccountEventUpdateUpdatedAtField({
    required this.accountId,
    required this.updateDate,
  });

  @override
  List<Object> get props => [accountId, updateDate];
}

class AccountEventDeleteAccount extends AccountEvent {
  final String accountId;
  const AccountEventDeleteAccount({required this.accountId});

  @override
  List<Object> get props => [accountId];
}

class AccountEventMarkSynced extends AccountEvent {
  final String accountId;
  final DateTime expectedUpdatedAt;
  const AccountEventMarkSynced({
    required this.accountId,
    required this.expectedUpdatedAt,
  });

  @override
  List<Object> get props => [accountId, expectedUpdatedAt];
}

class AccountEventSyncUnsynced extends AccountEvent {
  final String accountId;
  const AccountEventSyncUnsynced({required this.accountId});

  @override
  List<Object> get props => [accountId];
}

class AccountEventUpdateBalance extends AccountEvent {
  final String accountId;
  final double amountDelta;
  final Completer<void>? localApplied;
  final VoiceTrace? trace;
  final ({String id, String userId, String currency})? voice;
  const AccountEventUpdateBalance({
    required this.accountId,
    required this.amountDelta,
    this.localApplied,
    this.trace,
    this.voice,
  });

  @override
  List<Object> get props => [accountId, amountDelta, ?localApplied, ?voice];
}

class AccountEventSyncPendingOnLogin extends AccountEvent {
  const AccountEventSyncPendingOnLogin();

  @override
  List<Object> get props => [];
}

class AccountEventCheckAndSyncPending extends AccountEvent {
  const AccountEventCheckAndSyncPending();

  @override
  List<Object> get props => [];
}

class AccountEventSetDefault extends AccountEvent {
  final String accountId;
  const AccountEventSetDefault({required this.accountId});

  @override
  List<Object> get props => [accountId];
}

class AccountEventUpdateExpiry extends AccountEvent {
  final String accountId;
  final String newExpiry;
  const AccountEventUpdateExpiry({
    required this.accountId,
    required this.newExpiry,
  });

  @override
  List<Object> get props => [accountId, newExpiry];
}

class AccountEventActivateVoiceOwner extends AccountEvent {
  const AccountEventActivateVoiceOwner(this.owner, this.completed);
  final String owner;
  final Completer<void> completed;
}

class AccountEventApplyContribution extends AccountEvent {
  const AccountEventApplyContribution(this.accounts, this.completed);
  final List<AccountModel> accounts;
  final Completer<void> completed;
}
