import 'dart:async';
import 'dart:developer';

import 'package:budget_wise/category/data/constants/category_constants.dart';
import 'package:budget_wise/category/data/constants/system_category_seed.dart';
import 'package:budget_wise/category/data/models/category_model.dart';
import 'package:budget_wise/category/view_model/category_event.dart';
import 'package:budget_wise/category/view_model/category_state.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/transaction/data/models/transaction_extensions.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:flutter/widgets.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:uuid/uuid.dart';

class CategoryBloc extends HydratedBloc<CategoryEvent, CategoryState> {
  final SettingsBloc settingsBloc;
  final String ledgerOwnerId;
  late final StreamSubscription<String> _currencySubscription;
  List<TransactionModel>? _ledgerTransactions;

  CategoryBloc({required this.settingsBloc, required this.ledgerOwnerId})
    : super(const CategoryStateInitial(categoriesList: [])) {
    on<CategoryEventPreSeedDefaults>((event, emit) {
      if (state.categoriesList.isNotEmpty) return;
      _emitCategories(emit, _defaultCategories());
    });

    on<CategoryEventCreateCategory>((event, emit) {
      final category = event.category.copyWith(
        id: event.category.id.isEmpty ? const Uuid().v4() : event.category.id,
        userId: ledgerOwnerId,
        isSynced: false,
      );
      if (state.categoriesList.any(
        (existing) =>
            existing.id == category.id ||
            existing.categoryTitle == category.categoryTitle &&
                existing.type == category.type,
      )) {
        return;
      }
      _emitCategories(emit, [...state.categoriesList, category]);
    });

    on<CategoryEventUpdateCategory>((event, emit) {
      final category = event.category.copyWith(isSynced: false);
      _emitCategories(emit, [
        for (final existing in state.categoriesList)
          if (existing.id == category.id)
            category.copyWith(userId: existing.userId)
          else
            existing,
      ]);
    });

    on<CategoryEventDeleteCategory>((event, emit) {
      _emitCategories(emit, [
        for (final category in state.categoriesList)
          if (category.id != event.categoryId) category,
      ]);
    });

    on<CategoryEventRefreshTotals>((event, emit) {
      _ledgerTransactions = event.transactions ?? _ledgerTransactions;
      _emitCategories(emit, state.categoriesList);
    });

    _currencySubscription = settingsBloc.stream
        .map((settings) => settings.model.defaultCurrency)
        .distinct()
        .listen((_) {
          if (!isClosed && _ledgerTransactions != null) {
            add(const CategoryEventRefreshTotals.recalculate());
          }
        });

    // Keep default seeding after the first frame, as for the original rollout.
    if (state.categoriesList.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!isClosed) add(const CategoryEventPreSeedDefaults());
      });
    }
  }

  List<CategoryModel> _defaultCategories() {
    final now = DateTime.now();

    CategoryModel createCategory(
      String title,
      IconData icon,
      TransactionType type,
    ) => CategoryModel(
      id: const Uuid().v4(),
      userId: ledgerOwnerId,
      categoryTitle: title,
      categoryIcon: icon,
      type: type,
      isDefault: true,
      createdAt: now,
      updatedAt: now,
    );

    return [
      for (final entry in CategoryConstants.incomeCategories.entries)
        createCategory(entry.key, entry.value.icon, TransactionType.income),
      for (final entry in CategoryConstants.expenseCategories.entries)
        createCategory(entry.key, entry.value.icon, TransactionType.expense),
      for (final entry in CategoryConstants.transferCategories.entries)
        createCategory(entry.key, entry.value.icon, TransactionType.transfer),
      ...SystemCategorySeed.categories(ledgerOwnerId, now),
    ];
  }

  void _emitCategories(
    Emitter<CategoryState> emit,
    List<CategoryModel> categories,
  ) {
    final transactions = _ledgerTransactions;
    emit(
      CategoryStateSuccess(
        categoriesList: categories,
        totalSpentById: transactions == null
            ? {
                for (final category in categories)
                  category.id: state.totalSpentById[category.id] ?? 0.0,
              }
            : _buildTotals(categories, transactions),
      ),
    );
  }

  Map<String, double> _buildTotals(
    List<CategoryModel> categories,
    List<TransactionModel> transactions,
  ) {
    final currency = settingsBloc.state.model.defaultCurrency;
    final now = DateTime.now();
    final categoriesById = {for (final cat in categories) cat.id: cat};
    final totals = {for (final category in categories) category.id: 0.0};

    for (final transaction in transactions) {
      final category = categoriesById[transaction.categoryId];
      if (category == null ||
          transaction.transactionCurrency != currency ||
          !transaction.transactionAmount.isFinite) {
        continue;
      }

      // The category budget and its notification both use calendar-month spending.
      if (category.type == TransactionType.expense &&
          category.hasBudgetAmount &&
          (category.budgetAmount ?? 0.0) > 0 &&
          (transaction.type != TransactionType.expense ||
              transaction.isTransferLeg ||
              transaction.isSystemTransaction ||
              transaction.transactionDate.year != now.year ||
              transaction.transactionDate.month != now.month)) {
        continue;
      }

      totals[category.id] =
          totals[category.id]! + transaction.transactionAmount;
    }
    return totals;
  }

  @override
  Future<void> close() async {
    await _currencySubscription.cancel();
    await super.close();
  }

  @override
  CategoryState? fromJson(Map<String, dynamic> json) {
    try {
      final List<dynamic>? list = json['categoryList'];
      if (list == null) {
        return const CategoryStateInitial(categoriesList: []);
      }
      final categories = list
          .map((category) => CategoryModel.fromMap(category))
          .toList();
      final totals = json['totalSpentById'];
      return CategoryStateSuccess(
        categoriesList: categories,
        totalSpentById: {
          for (final category in categories)
            category.id: totals is Map && totals[category.id] is num
                ? (totals[category.id] as num).toDouble()
                : 0.0,
        },
      );
    } catch (error, stackTrace) {
      log(
        'Could not read local categories',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  @override
  Map<String, dynamic> toJson(CategoryState state) => {
    'categoryList': state.categoriesList
        .map((category) => category.toMap())
        .toList(),
    'totalSpentById': state.totalSpentById,
  };
}
