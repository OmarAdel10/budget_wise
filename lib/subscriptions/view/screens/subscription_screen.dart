import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/utils/app_toast.dart';
import 'package:budget_wise/subscriptions/view/screens/add_subscription_bottom_sheet.dart';
import 'package:budget_wise/subscriptions/view/screens/subscription_details_screen.dart';
import 'package:budget_wise/subscriptions/view/widgets/subscription_card.dart';
import 'package:budget_wise/subscriptions/view/widgets/subscription_empty_state.dart';
import 'package:budget_wise/subscriptions/view/widgets/subscription_summary_header.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_event.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_view_model.dart';
import 'package:budget_wise/subscriptions/view_model/subscription_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class SubscriptionScreen extends StatelessWidget {
  static const routeName = '/subscriptions';

  const SubscriptionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.primaryBackground,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Text(
          context.l10n.subscriptions,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: true,
      ),
      body: BlocBuilder<SubscriptionBloc, SubscriptionState>(
        buildWhen: (previous, current) =>
            previous.subscriptions != current.subscriptions ||
            previous.isLoading != current.isLoading,
        builder: (context, state) {
          if (state.isLoading && state.subscriptions.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state.subscriptions.isEmpty) {
            return const SubscriptionEmptyState();
          }

          final ordered = [...state.subscriptions]
            ..sort((a, b) {
              if (a.inActive != b.inActive) return a.inActive ? 1 : -1;
              final dateOrder = a.nextBillingDate.compareTo(b.nextBillingDate);
              return dateOrder == 0 ? a.id.compareTo(b.id) : dateOrder;
            });

          return CustomScrollView(
            slivers: [
              const SubscriptionSummaryHeader(),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final subscription = ordered[index];
                    return RepaintBoundary(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Slidable(
                          endActionPane: ActionPane(
                            motion: const StretchMotion(),
                            extentRatio: 0.25,
                            children: [
                              SlidableAction(
                                onPressed: (context) {
                                  final subBloc = context
                                      .read<SubscriptionBloc>();

                                  AppToast.show(
                                    context,
                                    type: AppToastType.deleteWithUndo,
                                    title: context.l10n.subscriptionDeleted,
                                    onCompleted: () {
                                      subBloc.add(
                                        SubscriptionDeleted(
                                          id: subscription.id,
                                        ),
                                      );
                                    },
                                  );
                                },
                                backgroundColor: AppColors.danger,
                                foregroundColor: Colors.white,
                                icon: PhosphorIconsBold.trash,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                              ),
                            ],
                          ),
                          child: SubscriptionCard(
                            subscription: subscription,
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                SubscriptionDetailsScreen.routeName,
                                arguments: subscription.id,
                              );
                            },
                          ),
                        ),
                      ),
                    );
                  }, childCount: ordered.length),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 100),
              ), // Space for FAB
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            useSafeArea: true,
            builder: (context) => const AddSubscriptionBottomSheet(),
          );
        },
        backgroundColor: AppColors.primaryAccent,
        foregroundColor: AppColors.textInverse,
        child: const Icon(PhosphorIconsBold.plus, color: AppColors.textPrimary),
      ),
    );
  }
}
