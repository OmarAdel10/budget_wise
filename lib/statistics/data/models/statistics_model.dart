import 'dart:convert';

import 'package:budget_wise/shared/data/models/financial_breakdown_item.dart';
import 'package:budget_wise/shared/utils/toggle_option_enum.dart';
import 'package:equatable/equatable.dart';

enum StatisticsSorting { highestAmount, lowestAmount, alphabetical }

class StatisticsModel extends Equatable {
  final double totalIncome;
  final double totalExpenses;
  final double totalSavings;
  final double totalSubscriptions;
  final List<FinancialBreakdownItem> incomeBreakdown;
  final List<FinancialBreakdownItem> expenseBreakdown;
  final List<FinancialBreakdownItem> savingsBreakdown;
  final List<FinancialBreakdownItem> subscriptionBreakdown;
  final List<double> dailyIncomeTrend;
  final List<double> dailyExpenseTrend;
  final List<double> dailySavingsTrend;
  final List<double> dailySubscriptionTrend;
  final StatisticsSorting sortingType;
  final DateTime selectedMonth;
  final ToggleOption toggleType;
  final String selectedCurrency;
  final List<String> availableCurrencies;

  const StatisticsModel({
    required this.totalIncome,
    required this.totalExpenses,
    required this.totalSavings,
    required this.totalSubscriptions,
    required this.incomeBreakdown,
    required this.expenseBreakdown,
    required this.savingsBreakdown,
    required this.subscriptionBreakdown,
    required this.dailyIncomeTrend,
    required this.dailyExpenseTrend,
    required this.dailySavingsTrend,
    required this.dailySubscriptionTrend,
    required this.sortingType,
    required this.selectedMonth,
    this.toggleType = ToggleOption.income,
    this.selectedCurrency = 'EGP',
    this.availableCurrencies = const ['EGP'],
  });

  @override
  List<Object?> get props => [
    totalIncome,
    totalExpenses,
    totalSavings,
    totalSubscriptions,
    incomeBreakdown,
    expenseBreakdown,
    savingsBreakdown,
    subscriptionBreakdown,
    dailyIncomeTrend,
    dailyExpenseTrend,
    dailySavingsTrend,
    dailySubscriptionTrend,
    sortingType,
    selectedMonth,
    toggleType,
    selectedCurrency,
    availableCurrencies,
  ];

  StatisticsModel copyWith({
    double? totalIncome,
    double? totalExpenses,
    double? totalSavings,
    double? totalSubscriptions,
    List<FinancialBreakdownItem>? incomeBreakdown,
    List<FinancialBreakdownItem>? expenseBreakdown,
    List<FinancialBreakdownItem>? savingsBreakdown,
    List<FinancialBreakdownItem>? subscriptionBreakdown,
    List<double>? dailyIncomeTrend,
    List<double>? dailyExpenseTrend,
    List<double>? dailySavingsTrend,
    List<double>? dailySubscriptionTrend,
    StatisticsSorting? sortingType,
    DateTime? selectedMonth,
    ToggleOption? toggleType,
    String? selectedCurrency,
    List<String>? availableCurrencies,
  }) {
    return StatisticsModel(
      totalIncome: totalIncome ?? this.totalIncome,
      totalExpenses: totalExpenses ?? this.totalExpenses,
      totalSavings: totalSavings ?? this.totalSavings,
      totalSubscriptions: totalSubscriptions ?? this.totalSubscriptions,
      incomeBreakdown: incomeBreakdown ?? this.incomeBreakdown,
      expenseBreakdown: expenseBreakdown ?? this.expenseBreakdown,
      savingsBreakdown: savingsBreakdown ?? this.savingsBreakdown,
      subscriptionBreakdown:
          subscriptionBreakdown ?? this.subscriptionBreakdown,
      dailyIncomeTrend: dailyIncomeTrend ?? this.dailyIncomeTrend,
      dailyExpenseTrend: dailyExpenseTrend ?? this.dailyExpenseTrend,
      dailySavingsTrend: dailySavingsTrend ?? this.dailySavingsTrend,
      dailySubscriptionTrend:
          dailySubscriptionTrend ?? this.dailySubscriptionTrend,
      sortingType: sortingType ?? this.sortingType,
      selectedMonth: selectedMonth ?? this.selectedMonth,
      toggleType: toggleType ?? this.toggleType,
      selectedCurrency: selectedCurrency ?? this.selectedCurrency,
      availableCurrencies: availableCurrencies ?? this.availableCurrencies,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'totalIncome': totalIncome,
      'totalExpenses': totalExpenses,
      'totalSavings': totalSavings,
      'totalSubscriptions': totalSubscriptions,
      'incomeBreakdown': incomeBreakdown.map((x) => x.toMap()).toList(),
      'expenseBreakdown': expenseBreakdown.map((x) => x.toMap()).toList(),
      'savingsBreakdown': savingsBreakdown.map((x) => x.toMap()).toList(),
      'subscriptionBreakdown': subscriptionBreakdown
          .map((x) => x.toMap())
          .toList(),
      'dailyIncomeTrend': dailyIncomeTrend,
      'dailyExpenseTrend': dailyExpenseTrend,
      'dailySavingsTrend': dailySavingsTrend,
      'dailySubscriptionTrend': dailySubscriptionTrend,
      'sortingType': sortingType.index,
      'selectedMonth': selectedMonth.millisecondsSinceEpoch,
      'toggleType': toggleType.index,
      'selectedCurrency': selectedCurrency,
      'availableCurrencies': availableCurrencies,
    };
  }

  factory StatisticsModel.fromMap(Map<String, dynamic> map) {
    return StatisticsModel(
      totalIncome: (map['totalIncome'] as num).toDouble(),
      totalExpenses: (map['totalExpenses'] as num).toDouble(),
      totalSavings: (map['totalSavings'] as num).toDouble(),
      totalSubscriptions: (map['totalSubscriptions'] as num).toDouble(),
      incomeBreakdown: List<FinancialBreakdownItem>.from(
        (map['incomeBreakdown'] as List<dynamic>).map<FinancialBreakdownItem>(
          (x) => FinancialBreakdownItem.fromMap(x as Map<String, dynamic>),
        ),
      ),
      expenseBreakdown: List<FinancialBreakdownItem>.from(
        (map['expenseBreakdown'] as List<dynamic>).map<FinancialBreakdownItem>(
          (x) => FinancialBreakdownItem.fromMap(x as Map<String, dynamic>),
        ),
      ),
      savingsBreakdown: List<FinancialBreakdownItem>.from(
        (map['savingsBreakdown'] as List<dynamic>?)
                ?.map<FinancialBreakdownItem>(
                  (x) =>
                      FinancialBreakdownItem.fromMap(x as Map<String, dynamic>),
                ) ??
            [],
      ),
      subscriptionBreakdown: List<FinancialBreakdownItem>.from(
        (map['subscriptionBreakdown'] as List<dynamic>?)
                ?.map<FinancialBreakdownItem>(
                  (x) =>
                      FinancialBreakdownItem.fromMap(x as Map<String, dynamic>),
                ) ??
            [],
      ),
      dailyIncomeTrend: List<double>.from(map['dailyIncomeTrend'] as List),
      dailyExpenseTrend: List<double>.from(map['dailyExpenseTrend'] as List),
      dailySavingsTrend: List<double>.from(map['dailySavingsTrend'] as List),
      dailySubscriptionTrend: List<double>.from(
        map['dailySubscriptionTrend'] as List,
      ),
      sortingType: StatisticsSorting.values[map['sortingType'] as int],
      selectedMonth: DateTime.fromMillisecondsSinceEpoch(
        map['selectedMonth'] as int,
      ),
      selectedCurrency: map['selectedCurrency'] as String? ?? 'EGP',
      availableCurrencies: List<String>.from(
        map['availableCurrencies'] as List? ?? const ['EGP'],
      ),
      toggleType:
          map['toggleType'] != null &&
              (map['toggleType'] as num).toInt() < ToggleOption.values.length
          ? ToggleOption.values[(map['toggleType'] as num).toInt()]
          : ToggleOption.expense,
    );
  }

  String toJson() => json.encode(toMap());

  factory StatisticsModel.fromJson(String source) =>
      StatisticsModel.fromMap(json.decode(source) as Map<String, dynamic>);
}
