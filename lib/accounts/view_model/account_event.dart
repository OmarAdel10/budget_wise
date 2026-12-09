import 'package:budget_wise/sst/data/diagnostics/voice_diagnostics.dart';

import 'dart:async';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:equatable/equatable.dart';
import 'package:budget_wise/buckets/data/models/savings_movement.dart';

sealed class AccountEvent extends Equatable {
  const AccountEvent();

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

class AccountEventEnsureSavingsAccount extends AccountEvent {
  const AccountEventEnsureSavingsAccount(this.account, this.completed);

  final AccountModel account;
  final Completer<void> completed;
}

class AccountEventApplySavingsMovement extends AccountEvent {
  const AccountEventApplySavingsMovement(this.movement, this.completed);

  final SavingsMovement movement;
  final Completer<void> completed;
}
