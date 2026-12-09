import 'package:budget_wise/buckets/view_model/buckets_view_model.dart';
import 'package:budget_wise/category/view_model/category_view_model.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/models/financial_breakdown_item.dart';
import 'package:budget_wise/shared/utils/toggle_option_enum.dart';
import 'package:budget_wise/shared/widgets/month_selector.dart';
import 'package:budget_wise/shared/widgets/type_tab_bar.dart';
import 'package:budget_wise/statistics/view/widgets/category_chart_section.dart';
import 'package:budget_wise/statistics/view/widgets/category_list_section.dart';
import 'package:budget_wise/statistics/view/widgets/statistics_format.dart';
import 'package:budget_wise/statistics/view/widgets/statistics_transactions_sheet.dart';
import 'package:budget_wise/statistics/view/widgets/summary_cards.dart';
import 'package:budget_wise/statistics/view/widgets/trend_chart_section.dart';
import 'package:budget_wise/statistics/view_model/statistics_event.dart';
import 'package:budget_wise/statistics/view_model/statistics_state.dart';
import 'package:budget_wise/statistics/view_model/statistics_view_model.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_view_model.dart';
import 'package:budget_wise/transaction/data/models/transaction_model.dart';
import 'package:budget_wise/transaction/view_model/transaction_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class StatisticsScreen extends StatelessWidget {
  const StatisticsScreen({super.key, this.showBackButton = false});

  final bool showBackButton;

  @override
  Widget build(BuildContext context) {
    final defaultCurrency = context
        .read<SettingsBloc>()
        .state
        .model
        .defaultCurrency;
    final uncategorizedLabel = context.uncategorizedStatistics;
    final savingsLabel = context.l10n.navSavings;
    final subscriptionsLabel = context.paidSubscriptions;
    return BlocProvider(
      create: (ctx) => StatisticsBloc(
        transactionBloc: ctx.read<TransactionBloc>(),
        categoryBloc: ctx.read<CategoryBloc>(),
        savingsBloc: ctx.read<BucketsBloc>(),
        subscriptionBloc: ctx.read<SubscriptionBloc>(),
        defaultCurrency: defaultCurrency,
        unavailableCategoryLabel: uncategorizedLabel,
        savingsLabel: savingsLabel,
        subscriptionsLabel: subscriptionsLabel,
      ),
      child: StatisticsScreenBody(showBackButton: showBackButton),
    );
  }
}

class StatisticsScreenBody extends StatefulWidget {
  static const String routeName = '/stats-screen';
  const StatisticsScreenBody({super.key, this.showBackButton = false});

  final bool showBackButton;

  @override
  State<StatisticsScreenBody> createState() => _StatisticsScreenBodyState();
}

class _StatisticsScreenBodyState extends State<StatisticsScreenBody> {
  late final ValueNotifier<bool> _isTrendExpandedNotifier;
  late final ValueNotifier<ToggleOption> _toggleOptionNotifier;

  @override
  void initState() {
    super.initState();
    _isTrendExpandedNotifier = ValueNotifier(true);
    _toggleOptionNotifier = ValueNotifier(
      context.read<StatisticsBloc>().state.model.toggleType,
    );
    _toggleOptionNotifier.addListener(() {
      context.read<StatisticsBloc>().add(
        StatisticsEventToggleType(_toggleOptionNotifier.value),
      );
    });
  }

  @override
  void dispose() {
    _isTrendExpandedNotifier.dispose();
    _toggleOptionNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bloc = context.read<StatisticsBloc>();
    return Scaffold(
      backgroundColor: AppColors.primaryBackground,
      appBar: AppBar(
        backgroundColor: AppColors.primaryBackground,
        elevation: 0,
        automaticallyImplyLeading: widget.showBackButton,
        title: Text(
          context.l10n.financialStatistics,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: BlocBuilder<StatisticsBloc, StatisticsState>(
        builder: (context, state) {
          final model = state.model;
          final month = model.selectedMonth;
          final currency = model.selectedCurrency;
          final List<FinancialBreakdownItem> selectedBreakdown =
              switch (model.toggleType) {
                ToggleOption.income => model.incomeBreakdown,
                ToggleOption.expense => model.expenseBreakdown,
                ToggleOption.savings => model.savingsBreakdown,
                ToggleOption.subscription => model.subscriptionBreakdown,
                ToggleOption.transfer => const [],
              };
          final hasTrend = [
            model.dailyIncomeTrend,
            model.dailyExpenseTrend,
            model.dailySavingsTrend,
            model.dailySubscriptionTrend,
          ].any((values) => values.any((amount) => amount != 0));
          return Column(
            children: [
              MonthSelector(
                selectedMonth: month,
                onPrevious: () => bloc.add(
                  StatisticsEventLoadRequested(
                    DateTime(month.year, month.month - 1),
                  ),
                ),
                onNext: () => bloc.add(
                  StatisticsEventLoadRequested(
                    DateTime(month.year, month.month + 1),
                  ),
                ),
              ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      sliver: SliverList.list(
                        children: [
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: PopupMenuButton<String>(
                              tooltip: context.l10n.selectCurrency,
                              initialValue: currency,
                              onSelected: (code) => bloc.add(
                                StatisticsEventLoadRequested(null, code),
                              ),
                              itemBuilder: (context) => [
                                for (final code in model.availableCurrencies)
                                  PopupMenuItem(value: code, child: Text(code)),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.sm,
                                  vertical: AppSpacing.md,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      currency,
                                      style: AppTextStyles.bodyMedium,
                                    ),
                                    const Icon(Icons.arrow_drop_down),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          SummaryCards(
                            totalIncome: model.totalIncome,
                            totalExpenses: model.totalExpenses,
                            totalSavings: model.totalSavings,
                            totalSubscriptions: model.totalSubscriptions,
                            currency: currency,
                            onIncomeTap: () => showStatisticsTransactions(
                              context,
                              month: month,
                              currency: currency,
                              type: TransactionType.income,
                            ),
                            onExpenseTap: () => showStatisticsTransactions(
                              context,
                              month: month,
                              currency: currency,
                              type: TransactionType.expense,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TypeTabBar.forToggleOptions(
                            selectionNotifier: _toggleOptionNotifier,
                            options: const [
                              ToggleOption.income,
                              ToggleOption.expense,
                              ToggleOption.savings,
                              ToggleOption.subscription,
                            ],
                          ),
                          if (hasTrend) ...[
                            const SizedBox(height: AppSpacing.xl),
                            TrendChartSection(
                              dailyIncomeTrend: model.dailyIncomeTrend,
                              dailyExpenseTrend: model.dailyExpenseTrend,
                              dailySavingsTrend: model.dailySavingsTrend,
                              dailySubscriptionTrend:
                                  model.dailySubscriptionTrend,
                              isTrendExpandedNotifier: _isTrendExpandedNotifier,
                              currency: currency,
                            ),
                          ],
                          if (selectedBreakdown.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xl * 2,
                              ),
                              child: Center(
                                child: Text(
                                  context.l10n.noDataThisMonth,
                                  style: AppTextStyles.bodyLarge.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            )
                          else ...[
                            const SizedBox(height: AppSpacing.xl),
                            CategoryChartSection(
                              breakdown: selectedBreakdown,
                              toggleType: model.toggleType,
                              currency: currency,
                            ),
                            const SizedBox(height: AppSpacing.md),
                            CategoryListHeader(
                              toggleType: model.toggleType,
                              currentSorting: model.sortingType,
                              onSortChanged: (type) {
                                bloc.add(StatisticsEventSortChanged(type));
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (selectedBreakdown.isNotEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                        ),
                        sliver: CategoryListSliver(
                          breakdown: selectedBreakdown,
                          toggleType: model.toggleType,
                          currency: currency,
                        ),
                      ),
                    const SliverToBoxAdapter(
                      child: SizedBox(height: AppSpacing.xl),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
