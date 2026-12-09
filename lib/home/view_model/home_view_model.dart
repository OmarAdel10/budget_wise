import 'dart:async';

import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/shared/data/models/financial_breakdown_item.dart';
import 'package:budget_wise/home/data/models/home_model.dart';
import 'package:budget_wise/statistics/data/models/statistics_transactions.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/home/view_model/home_event.dart';
import 'package:budget_wise/home/view_model/home_state.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  final SettingsBloc settingsBloc;
  final CategoryBloc categoryBloc;
  final TransactionBloc transactionBloc;
  late final StreamSubscription _transSub;
  late final StreamSubscription _catSub;
  late final StreamSubscription _accountSub;
  late final StreamSubscription _currencySub;

  HomeBloc({
    required this.settingsBloc,
    required this.transactionBloc,
    required this.categoryBloc,
  }) : super(
         HomeStateInitial(
           model: HomeModel(
             totalIncome: 0,
             totalExpenses: 0,
             summaryCurrency: settingsBloc.state.model.defaultCurrency,
             currentMonth: DateTime.now(),
             categories: [],
             transactions: [],
           ),
         ),
       ) {
    on<HomeEventLoadAllData>((event, emit) async {
      _loadData(emit, monthDate: event.monthDate, accountId: event.accountId);
    });

    on<HomeEventChangeMonth>((event, emit) async {
      _loadData(emit, monthDate: event.monthDate);
    });

    on<HomeEventChangeAccountFilter>((event, emit) async {
      _loadData(
        emit,
        accountId: event.accountId,
        clearAccountFilter: event.accountId == null,
      );
    });

    on<HomeEventFilterByCategory>((event, emit) async {
      emit(
        HomeStateSuccess(
          model: state.model.copyWith(
            selectedCategoryId: event.categoryId,
            clearSelectedCategoryId: event.categoryId == null,
          ),
        ),
      );
      _loadData(emit, categoryId: event.categoryId);
    });

    _transSub = transactionBloc.stream.listen(
      (_) => add(HomeEventLoadAllData(state.model.currentMonth)),
    );
    _catSub = categoryBloc.stream.listen(
      (_) => add(HomeEventLoadAllData(state.model.currentMonth)),
    );
    _accountSub = transactionBloc.accountBloc.stream
        .map((state) => state.accountsList)
        .distinct()
        .listen((_) => add(HomeEventLoadAllData(state.model.currentMonth)));
    _currencySub = settingsBloc.stream
        .map((state) => state.model.defaultCurrency)
        .distinct()
        .listen((_) => add(HomeEventLoadAllData(state.model.currentMonth)));
  }

  void _loadData(
    Emitter<HomeState> emit, {
    DateTime? monthDate,
    String? accountId,
    String? categoryId,
    bool clearAccountFilter = false,
  }) {
    try {
      final currentMonth = monthDate ?? state.model.currentMonth;
      final requestedAccountId = clearAccountFilter
          ? null
          : accountId ?? state.model.filterAccountId;
      final selectedAccount = transactionBloc.accountBloc.state.accountsList
          .where((account) => account.id == requestedAccountId)
          .firstOrNull;
      final currentAccountId = selectedAccount?.id;
      final summaryCurrency = selectedAccount?.accountType == AccountType.gold
          ? null
          : selectedAccount?.currency ??
                settingsBloc.state.model.defaultCurrency;
      final currentCategoryId = categoryId ?? state.model.selectedCategoryId;

      final allTransactions = transactionBloc.state.transactionsList;
      final allCategories = categoryBloc.state.categoriesList;

      double income = 0;
      double expenses = 0;
      Map<String, double> spendingMap = {};

      final monthTransactions = allTransactions.where((trans) {
        return trans.transactionDate.year == currentMonth.year &&
            trans.transactionDate.month == currentMonth.month;
      }).toList();

      final filteredTransactions = currentAccountId == null
          ? monthTransactions
          : monthTransactions
                .where((t) => t.accountId == currentAccountId)
                .toList();

      for (final transaction in filteredTransactions) {
        if (transaction.transactionCurrency != summaryCurrency ||
            !countsAsCashFlow(transaction) ||
            !isStatisticsAmount(transaction)) {
          continue;
        }
        if (transaction.type == TransactionType.income) {
          income += transaction.transactionAmount;
        } else {
          expenses += transaction.transactionAmount;
        }

        spendingMap[transaction.categoryId] =
            (spendingMap[transaction.categoryId] ?? 0.0) +
            transaction.transactionAmount;
      }

      final List<FinancialBreakdownItem> categoriesWithSpendingList =
          allCategories.map((cat) {
            return FinancialBreakdownItem(
              source: cat,
              sourceType: StatisticsSourceType.category,
              amount: spendingMap[cat.id] ?? 0.0,
              percentage: 0.0,
            );
          }).toList();

      final finalTransactions = currentCategoryId == null
          ? filteredTransactions
          : filteredTransactions
                .where((t) => t.categoryId == currentCategoryId)
                .toList();

      emit(
        HomeStateSuccess(
          model: state.model.copyWith(
            categories: categoriesWithSpendingList,
            currentMonth: currentMonth,
            filterAccountId: currentAccountId,
            selectedCategoryId: currentCategoryId,
            clearSelectedCategoryId: currentCategoryId == null,
            totalIncome: income,
            totalExpenses: expenses,
            summaryCurrency: summaryCurrency,
            clearSummaryCurrency: summaryCurrency == null,
            transactions: finalTransactions,
          ),
        ),
      );
    } catch (e) {
      emit(HomeStateError(model: state.model, message: e.toString()));
    }
  }

  @override
  Future<void> close() async {
    await Future.wait([
      _transSub.cancel(),
      _catSub.cancel(),
      _accountSub.cancel(),
      _currencySub.cancel(),
    ]);
    return super.close();
  }
}
