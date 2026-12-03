import 'package:budget_wise/buckets/data/models/savings_movement.dart';
import 'package:budget_wise/transaction/data/models/transaction_extensions.dart';
import 'dart:async';

import 'package:budget_wise/buckets/view_model/buckets_view_model.dart';
import 'package:budget_wise/category/data/models/category_model.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/shared/data/models/financial_breakdown_item.dart';
import 'package:budget_wise/statistics/data/models/statistics_model.dart';
import 'package:budget_wise/statistics/data/models/statistics_transactions.dart';
import 'package:budget_wise/statistics/view_model/statistics_event.dart';
import 'package:budget_wise/statistics/view_model/statistics_state.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_view_model.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class StatisticsBloc extends Bloc<StatisticsEvent, StatisticsState> {
  final TransactionBloc transactionBloc;
  final CategoryBloc categoryBloc;
  final BucketsBloc savingsBloc;
  final SubscriptionBloc subscriptionBloc;
  final String defaultCurrency;
  final String unavailableCategoryLabel;
  final String savingsLabel;
  final String subscriptionsLabel;
  final _subscriptions = <StreamSubscription<Object?>>[];
  static final _currencyCode = RegExp(r'^[A-Z]{3}$');

  StatisticsBloc({
    required this.transactionBloc,
    required this.categoryBloc,
    required this.savingsBloc,
    required this.subscriptionBloc,
    required this.defaultCurrency,
    required this.unavailableCategoryLabel,
    required this.savingsLabel,
    required this.subscriptionsLabel,
  }) : super(
         StatisticsStateInitial(
           StatisticsModel(
             totalIncome: 0,
             totalExpenses: 0,
             totalSavings: 0,
             totalSubscriptions: 0,
             incomeBreakdown: const [],
             expenseBreakdown: const [],
             savingsBreakdown: const [],
             subscriptionBreakdown: const [],
             dailyIncomeTrend: const [],
             dailyExpenseTrend: const [],
             dailySavingsTrend: const [],
             dailySubscriptionTrend: const [],
             sortingType: StatisticsSorting.highestAmount,
             selectedMonth: DateTime.now(),
             selectedCurrency: defaultCurrency,
             availableCurrencies: [defaultCurrency],
           ),
         ),
       ) {
    on<StatisticsEventLoadRequested>(_load);
    on<StatisticsEventSortChanged>((event, emit) {
      final old = state.model;
      emit(
        StatisticsStateSuccess(
          old.copyWith(
            sortingType: event.sortingType,
            incomeBreakdown: _sorted(old.incomeBreakdown, event.sortingType),
            expenseBreakdown: _sorted(old.expenseBreakdown, event.sortingType),
            savingsBreakdown: _sorted(old.savingsBreakdown, event.sortingType),
            subscriptionBreakdown: _sorted(
              old.subscriptionBreakdown,
              event.sortingType,
            ),
          ),
        ),
      );
    });
    on<StatisticsEventToggleType>((event, emit) {
      emit(
        StatisticsStateSuccess(
          state.model.copyWith(toggleType: event.toggleType),
        ),
      );
    });

    for (final changes in <Stream<Object?>>[
      transactionBloc.stream,
      categoryBloc.stream,
      savingsBloc.stream,
      subscriptionBloc.stream,
    ]) {
      _subscriptions.add(
        changes.listen((_) {
          if (!isClosed) add(const StatisticsEventLoadRequested());
        }),
      );
    }
    add(const StatisticsEventLoadRequested());
  }

  void _load(
    StatisticsEventLoadRequested event,
    Emitter<StatisticsState> emit,
  ) {
    final current = state.model;
    final month = event.selectedMonth ?? current.selectedMonth;
    final availableCurrencies = {
      defaultCurrency,
      for (final transaction in transactionBloc.state.transactionsList)
        if (isStatisticsAmount(transaction) &&
            (countsAsCashFlow(transaction) ||
                isSavingsContribution(transaction)) &&
            _currencyCode.hasMatch(transaction.transactionCurrency))
          transaction.transactionCurrency,
    }.toList()..sort();
    final requestedCurrency =
        event.selectedCurrency ?? current.selectedCurrency;
    final currency = availableCurrencies.contains(requestedCurrency)
        ? requestedCurrency
        : defaultCurrency;
    final days = DateTime(month.year, month.month + 1, 0).day;
    final incomeTrend = List.filled(days, 0.0);
    final expenseTrend = List.filled(days, 0.0);
    final savingTrend = List.filled(days, 0.0);
    final subscriptionTrend = List.filled(days, 0.0);
    final incomeAmounts = <String, double>{};
    final expenseAmounts = <String, double>{};
    final savingAmounts = <String, double>{};
    final subscriptionAmounts = <(String?, String), double>{};
    final goals = savingsBloc.state.savingsList;
    final subscriptions = subscriptionBloc.state.subscriptions;

    void add<K>(
      Map<K, double> amounts,
      List<double> trend,
      K key,
      TransactionModel transaction, {
      int direction = 1,
    }) {
      final amount = transaction.transactionAmount * direction;
      amounts.update(
        key,
        (previous) => previous + amount,
        ifAbsent: () => amount,
      );
      trend[statisticsLocalDate(transaction).day - 1] += amount;
    }

    for (final transaction in transactionBloc.state.transactionsList) {
      if (transaction.transactionCurrency != currency ||
          !isStatisticsAmount(transaction) ||
          !isInStatisticsMonth(transaction, month)) {
        continue;
      }
      if (isSavingsContribution(transaction)) {
        final reversal = SavingsMovement.isReversalLeg(transaction);
        final goalLeg = reversal
            ? TransactionType.expense
            : TransactionType.income;
        if (transaction.type == goalLeg) {
          add(
            savingAmounts,
            savingTrend,
            transaction.accountId,
            transaction,
            direction: reversal ? -1 : 1,
          );
        }
        continue;
      }
      if (!countsAsCashFlow(transaction)) continue;
      if (transaction.type == TransactionType.income) {
        add(
          incomeAmounts,
          incomeTrend,
          transaction.reportingCategoryId,
          transaction,
        );
      } else {
        add(
          expenseAmounts,
          expenseTrend,
          transaction.reportingCategoryId,
          transaction,
        );
        final subscriptionId = recordedSubscriptionId(transaction);
        final subscriptionName = recordedSubscriptionName(transaction);
        if (subscriptionId != null || subscriptionName != null) {
          final label = subscriptionId == null
              ? subscriptionName!
              : subscriptionsLabel;
          add(subscriptionAmounts, subscriptionTrend, (
            subscriptionId,
            label,
          ), transaction);
        }
      }
    }

    final income = _total(incomeAmounts);
    final expense = _total(expenseAmounts);
    final saved = _total(savingAmounts);
    final paid = _total(subscriptionAmounts);
    final categories = categoryBloc.state.categoriesList;

    List<FinancialBreakdownItem> categoryBreakdown(
      Map<String, double> amounts,
      double total,
      TransactionType type,
    ) {
      final items = <FinancialBreakdownItem>[];
      var uncategorized = 0.0;
      final byId = {
        for (final category in categories)
          if (category.type == type && category.id.isNotEmpty)
            category.id: category,
      };
      for (final entry in amounts.entries) {
        final category = byId[entry.key];
        if (category == null) {
          uncategorized += entry.value;
        } else {
          items.add(
            FinancialBreakdownItem(
              source: category,
              sourceType: StatisticsSourceType.category,
              amount: entry.value,
              percentage: entry.value / total * 100,
            ),
          );
        }
      }
      if (uncategorized > 0) {
        items.add(
          _fallback(
            unavailableCategoryLabel,
            Icons.category_outlined,
            uncategorized,
            total,
            month,
          ),
        );
      }
      return items;
    }

    final savingBreakdown = <FinancialBreakdownItem>[];
    var unlinkedSavings = 0.0;
    final savingMovementMagnitude = savingAmounts.values.fold(
      0.0,
      (total, amount) => total + amount.abs(),
    );
    for (final entry in savingAmounts.entries) {
      if (entry.value == 0) continue;
      final matches = goals.where(
        (goal) =>
            goal.savingAccountId.isNotEmpty &&
            goal.savingAccountId == entry.key &&
            goal.currency == currency,
      );
      if (matches.length == 1) {
        savingBreakdown.add(
          FinancialBreakdownItem(
            source: matches.single,
            sourceType: StatisticsSourceType.savings,
            amount: entry.value,
            percentage: entry.value.abs() / savingMovementMagnitude * 100,
          ),
        );
      } else {
        unlinkedSavings += entry.value;
      }
    }
    if (unlinkedSavings != 0) {
      savingBreakdown.add(
        _fallback(
          savingsLabel,
          Icons.savings_outlined,
          unlinkedSavings,
          savingMovementMagnitude,
          month,
        ),
      );
    }

    final subscriptionBreakdown = <FinancialBreakdownItem>[];
    for (final entry in subscriptionAmounts.entries) {
      final (subscriptionId, label) = entry.key;
      final matches = subscriptions.where(
        (subscription) => subscriptionId != null
            ? subscription.id == subscriptionId
            : subscription.name == label && subscription.currency == currency,
      );
      subscriptionBreakdown.add(
        matches.length == 1
            ? FinancialBreakdownItem(
                source: matches.single,
                sourceType: StatisticsSourceType.subscription,
                amount: entry.value,
                percentage: entry.value / paid * 100,
              )
            : _fallback(
                label,
                Icons.receipt_long_outlined,
                entry.value,
                paid,
                month,
              ),
      );
    }

    emit(
      StatisticsStateSuccess(
        current.copyWith(
          totalIncome: income,
          totalExpenses: expense,
          totalSavings: saved,
          totalSubscriptions: paid,
          incomeBreakdown: _sorted(
            categoryBreakdown(incomeAmounts, income, TransactionType.income),
            current.sortingType,
          ),
          expenseBreakdown: _sorted(
            categoryBreakdown(expenseAmounts, expense, TransactionType.expense),
            current.sortingType,
          ),
          savingsBreakdown: _sorted(savingBreakdown, current.sortingType),
          subscriptionBreakdown: _sorted(
            subscriptionBreakdown,
            current.sortingType,
          ),
          dailyIncomeTrend: incomeTrend,
          dailyExpenseTrend: expenseTrend,
          dailySavingsTrend: savingTrend,
          dailySubscriptionTrend: subscriptionTrend,
          selectedMonth: month,
          selectedCurrency: currency,
          availableCurrencies: availableCurrencies,
        ),
      ),
    );
  }

  static double _total<K>(Map<K, double> amounts) =>
      amounts.values.fold(0.0, (sum, amount) => sum + amount);

  static FinancialBreakdownItem _fallback(
    String label,
    IconData icon,
    double amount,
    double total,
    DateTime month,
  ) => FinancialBreakdownItem(
    source: CategoryModel(
      categoryTitle: label,
      categoryIcon: icon,
      createdAt: month,
      updatedAt: month,
    ),
    sourceType: StatisticsSourceType.category,
    amount: amount,
    percentage: amount.abs() / total * 100,
  );

  static List<FinancialBreakdownItem> _sorted(
    List<FinancialBreakdownItem> items,
    StatisticsSorting type,
  ) => [...items]
    ..sort(switch (type) {
      StatisticsSorting.highestAmount => (a, b) => b.amount.compareTo(a.amount),
      StatisticsSorting.lowestAmount => (a, b) => a.amount.compareTo(b.amount),
      StatisticsSorting.alphabetical =>
        (a, b) => a.source.financialTitle.compareTo(b.source.financialTitle),
    });

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await super.close();
  }
}
