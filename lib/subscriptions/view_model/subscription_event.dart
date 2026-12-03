import 'dart:async';

import 'package:budget_wise/l10n/app_localizations.dart';
import 'package:budget_wise/subscriptions/data/models/subscription_model.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

abstract class SubscriptionEvent extends Equatable {
  const SubscriptionEvent();

  @override
  List<Object?> get props => [];
}

class SubscriptionsLoadRequested extends SubscriptionEvent {}

class SubscriptionAdded extends SubscriptionEvent {
  final SubscriptionModel subscription;
  const SubscriptionAdded(this.subscription);

  @override
  List<Object?> get props => [subscription];
}

class SubscriptionUpdated extends SubscriptionEvent {
  final SubscriptionModel subscription;
  const SubscriptionUpdated(this.subscription);

  @override
  List<Object?> get props => [subscription];
}

class SubscriptionDeleted extends SubscriptionEvent {
  final String id;
  const SubscriptionDeleted({required this.id});

  @override
  List<Object?> get props => [id];
}

class SubscriptionBulkCreate extends SubscriptionEvent {
  final List<SubscriptionModel> subscriptions;
  final Completer<void>? completer;

  const SubscriptionBulkCreate({required this.subscriptions, this.completer});

  @override
  List<Object?> get props => [subscriptions];
}

class SubscriptionPaid extends SubscriptionEvent {
  final String id;
  final DateTime expectedDueDate;
  final AppLocalizations l10n;
  final VoidCallback toastCallback;
  final Completer<void> completion;

  const SubscriptionPaid(
    this.id, {
    required this.expectedDueDate,
    required this.l10n,
    required this.toastCallback,
    required this.completion,
  });

  @override
  List<Object?> get props => [
    id,
    expectedDueDate,
    l10n,
    toastCallback,
    completion,
  ];
}
