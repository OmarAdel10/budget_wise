import 'package:budget_wise/shared/utils/toggle_option_enum.dart';
import 'package:equatable/equatable.dart';
import 'package:budget_wise/statistics/data/models/statistics_model.dart';

sealed class StatisticsEvent extends Equatable {
  const StatisticsEvent();

  @override
  List<Object?> get props => [];
}

class StatisticsEventLoadRequested extends StatisticsEvent {
  final DateTime? selectedMonth;
  final String? selectedCurrency;

  const StatisticsEventLoadRequested([
    this.selectedMonth,
    this.selectedCurrency,
  ]);

  @override
  List<Object?> get props => [selectedMonth, selectedCurrency];
}

class StatisticsEventSortChanged extends StatisticsEvent {
  final StatisticsSorting sortingType;

  const StatisticsEventSortChanged(this.sortingType);

  @override
  List<Object?> get props => [sortingType];
}

class StatisticsEventToggleType extends StatisticsEvent {
  final ToggleOption toggleType;

  const StatisticsEventToggleType(this.toggleType);

  @override
  List<Object?> get props => [toggleType];
}
