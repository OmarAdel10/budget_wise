import 'dart:async';

import 'package:budget_wise/buckets/data/models/saving_goal_model.dart';
import 'package:equatable/equatable.dart';

abstract class BucketsEvent extends Equatable {
  const BucketsEvent();

  @override
  List<Object?> get props => [];
}

class BucketsEventCreateGoal extends BucketsEvent {
  final SavingGoalModel model;
  final Completer<void>? completer;
  const BucketsEventCreateGoal({required this.model, this.completer});

  @override
  List<Object?> get props => [model];
}

class BucketsEventEditGoal extends BucketsEvent {
  final SavingGoalModel model;
  final Completer<void>? completer;
  const BucketsEventEditGoal({required this.model, this.completer});

  @override
  List<Object?> get props => [model];
}

class BucketsEventDeleteGoal extends BucketsEvent {
  final String goalId;
  const BucketsEventDeleteGoal({required this.goalId});

  @override
  List<Object?> get props => [goalId];
}

class BucketsEventToggleDayContribution extends BucketsEvent {
  final String goalId;
  final int day;
  final bool? expectedCompleted;
  const BucketsEventToggleDayContribution({
    required this.goalId,
    required this.day,
    this.expectedCompleted,
  });

  @override
  List<Object?> get props => [goalId, day, expectedCompleted];
}

class BucketsEventUpdateCustomAmount extends BucketsEvent {
  final String goalId;
  final int day;
  final double amount;
  const BucketsEventUpdateCustomAmount({
    required this.goalId,
    required this.day,
    required this.amount,
  });

  @override
  List<Object?> get props => [goalId, day, amount];
}

class BucketsEventBulkCreate extends BucketsEvent {
  final List<SavingGoalModel> goals;
  final Completer<void>? completer;

  const BucketsEventBulkCreate({required this.goals, this.completer});

  @override
  List<Object?> get props => [goals];
}
