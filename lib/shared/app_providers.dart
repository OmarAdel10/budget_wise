import 'package:budget_wise/accounts/view_model/account_view_model.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/currency_conversions/data/repositories/currency_repository.dart';
import 'package:budget_wise/currency_conversions/view_model/currency_bloc.dart';
import 'package:budget_wise/home/view_model/home_view_model.dart';
import 'package:budget_wise/notifications/view_model/notification_bloc.dart';
import 'package:budget_wise/transaction/data/repositories/merchant_category_learning_repository.dart';
import 'package:budget_wise/transaction/view_model/merchant_category_learning_bloc.dart';
import 'package:budget_wise/buckets/view_model/buckets_view_model.dart';
import 'package:budget_wise/settings/data/repositories/settings_repository.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_view_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:budget_wise/csv_export/service/csv_service.dart';
import 'package:budget_wise/csv_export/view_model/csv_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:budget_wise/shared/data/local_ledger_owner.dart';

class AppProviders {
  static Widget initProviders(Widget app, SharedPreferences prefs) {
    final owner = LocalLedgerOwner.restore(prefs, HydratedBloc.storage);
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider(create: (context) => SettingsRepository()),
        RepositoryProvider(create: (context) => CurrencyRepository(prefs)),
        RepositoryProvider(create: (context) => CsvService()),
        RepositoryProvider(
          create: (context) => MerchantCategoryLearningRepository(
            prefs: prefs,
            ledgerOwnerId: owner.id,
          ),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(lazy: false, create: (context) => NotificationBloc()),
          BlocProvider(
            create: (context) => SettingsBloc(
              settingsRepository: context.read<SettingsRepository>(),
            ),
          ),
          BlocProvider(
            create: (context) => CategoryBloc(
              ledgerOwnerId: owner.id,
              settingsBloc: context.read<SettingsBloc>(),
            ),
          ),
          BlocProvider(
            lazy: false,
            create: (context) => AccountBloc(
              settingsBloc: context.read<SettingsBloc>(),
              ledgerOwnerId: owner.id,
            ),
          ),
          BlocProvider(
            lazy: false,
            create: (context) => TransactionBloc(
              settingsBloc: context.read<SettingsBloc>(),
              accountBloc: context.read<AccountBloc>(),
              categoryBloc: context.read<CategoryBloc>(),
              ledgerOwnerId: owner.id,
            ),
          ),
          BlocProvider(
            lazy: false,
            create: (context) => BucketsBloc(
              settingsBloc: context.read<SettingsBloc>(),
              ledgerOwnerId: owner.id,
              accountBloc: context.read<AccountBloc>(),
              transactionBloc: context.read<TransactionBloc>(),
            ),
          ),
          BlocProvider(
            create: (ctx) => HomeBloc(
              settingsBloc: ctx.read<SettingsBloc>(),
              transactionBloc: ctx.read<TransactionBloc>(),
              categoryBloc: ctx.read<CategoryBloc>(),
            ),
          ),
          BlocProvider(
            lazy: false,
            create: (context) => SubscriptionBloc(
              ledgerOwnerId: owner.id,
              settingsBloc: context.read<SettingsBloc>(),
              accountBloc: context.read<AccountBloc>(),
              transactionBloc: context.read<TransactionBloc>(),
            ),
          ),
          BlocProvider(
            create: (context) =>
                CurrencyBloc(context.read<CurrencyRepository>()),
          ),
          BlocProvider(
            create: (context) => MerchantCategoryLearningBloc(
              repository: context.read<MerchantCategoryLearningRepository>(),
            ),
          ),
          BlocProvider(
            create: (context) => CsvBloc(
              csvService: CsvService(),
              transactionBloc: context.read<TransactionBloc>(),
              subscriptionBloc: context.read<SubscriptionBloc>(),
              savingsBloc: context.read<BucketsBloc>(),
            ),
          ),
        ],
        child: app,
      ),
    );
  }
}
