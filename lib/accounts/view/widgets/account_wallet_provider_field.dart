import 'package:budget_wise/accounts/data/data_source/account_constants.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';

import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:budget_wise/shared/utils/app_box_shadow.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class AccountWalletProviderField extends StatelessWidget {
  final Color iconBackgroundColor;
  final ValueNotifier<String?> selectedWalletProviderNotifier;
  final ValueNotifier<String> titleNotifier;
  final ValueNotifier<IconData> iconNotifier;
  final ValueNotifier<bool> isSelectedNotifier;
  final ValueChanged<String>? onProviderSelected;
  final VoidCallback? onPickerClosed;
  final String? errorText;

  const AccountWalletProviderField({
    super.key,
    required this.iconBackgroundColor,
    required this.selectedWalletProviderNotifier,
    required this.titleNotifier,
    required this.iconNotifier,
    required this.isSelectedNotifier,
    this.onProviderSelected,
    this.onPickerClosed,
    this.errorText,
  });

  void _onProviderSelected(
    IconData selectedIcon,
    String selectedTitle,
    bool isSelected,
    String? selectedProviderId,
  ) {
    titleNotifier.value = selectedTitle;
    iconNotifier.value = selectedIcon;
    isSelectedNotifier.value = isSelected;
    selectedWalletProviderNotifier.value = selectedProviderId;
    onProviderSelected?.call(selectedProviderId ?? '');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l10n.addAccountProviderLabel,
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        GestureDetector(
          onTap: () async {
            await Navigator.of(context).push(
              BottomSheetService.pageRoute(
                child: (context) {
                  final scrollController = PrimaryScrollController.of(context);
                  return _WalletProviderSelectionScreen(
                    onProviderSelect: _onProviderSelected,
                    iconColor: iconBackgroundColor,
                    scrollController: scrollController,
                  );
                },
              ),
            );
            if (context.mounted) onPickerClosed?.call();
          },
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.secondaryBackground,
              borderRadius: BorderRadius.all(
                Radius.circular(AppSpacing.radiusMd),
              ),
              border: Border.all(
                color: errorText == null
                    ? AppColors.borderColor
                    : AppColors.danger,
                width: errorText == null ? 0.2 : 1,
              ),
              boxShadow: [AppBoxShadow()],
            ),
            child: Row(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: isSelectedNotifier,
                  builder: (context, isSelected, child) {
                    return Container(
                      width: 35,
                      height: 35,
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? iconBackgroundColor.withValues(alpha: 0.2)
                            : AppColors.cardBackground,
                        border: Border.all(
                          color: isSelected
                              ? iconBackgroundColor
                              : AppColors.borderColor,
                          width: 0.5,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: ValueListenableBuilder<IconData>(
                        valueListenable: iconNotifier,
                        builder: (context, icon, child) {
                          return Icon(
                            icon,
                            color: isSelected
                                ? iconBackgroundColor
                                : AppColors.textSecondary,
                            size: 20,
                          );
                        },
                      ),
                    );
                  },
                ),
                const SizedBox(width: AppSpacing.lg),
                ValueListenableBuilder<String>(
                  valueListenable: titleNotifier,
                  builder: (context, text, child) {
                    return ValueListenableBuilder<bool>(
                      valueListenable: isSelectedNotifier,
                      builder: (context, isSelected, child) {
                        return Text(
                          text,
                          style: AppTextStyles.bodyLarge.copyWith(
                            color: isSelected
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                          ),
                        );
                      },
                    );
                  },
                ),
                const Spacer(),
                const Icon(
                  PhosphorIconsBold.caretRight,
                  color: AppColors.textSecondary,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
        if (errorText case final message?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(color: AppColors.danger),
            ),
          ),
      ],
    );
  }
}

class _WalletProviderSelectionScreen extends StatefulWidget {
  final Function(IconData, String, bool, String?) onProviderSelect;
  final Color iconColor;
  final ScrollController scrollController;

  const _WalletProviderSelectionScreen({
    required this.onProviderSelect,
    required this.iconColor,
    required this.scrollController,
  });

  @override
  State<_WalletProviderSelectionScreen> createState() =>
      _WalletProviderSelectionScreenState();
}

class _WalletProviderSelectionScreenState
    extends State<_WalletProviderSelectionScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryBackground,
      body: Padding(
        padding: EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BottomSheetService.header(
              title: context.l10n.addAccountProviderLabel,
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: CustomScrollView(
                controller: widget.scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.secondaryBackground,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusMd,
                        ),
                        border: Border.all(
                          color: AppColors.borderColor,
                          width: 0.4,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: Column(
                          children: AccountConstants.walletProviders.entries
                              .toList()
                              .asMap()
                              .entries
                              .map((entry) {
                                final index = entry.key;
                                final providerEntry = entry.value;
                                final providerName = providerEntry.key;
                                final providerId = providerEntry.value;
                                final isLastItem =
                                    index ==
                                    AccountConstants.walletProviders.length - 1;
                                return Column(
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        widget.onProviderSelect(
                                          PhosphorIconsRegular.deviceMobile,
                                          providerName,
                                          true,
                                          providerId,
                                        );
                                        Navigator.of(context).pop();
                                      },
                                      behavior: HitTestBehavior.opaque,
                                      child: _WalletProviderItem(
                                        providerName: providerName,
                                        icon: PhosphorIconsRegular.deviceMobile,
                                        iconColor: widget.iconColor,
                                      ),
                                    ),
                                    if (!isLastItem)
                                      const Divider(
                                        color: AppColors.borderColor,
                                      ),
                                  ],
                                );
                              })
                              .toList(),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: const SizedBox(height: AppSpacing.lg),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WalletProviderItem extends StatelessWidget {
  final IconData icon;
  final String providerName;
  final Color iconColor;

  const _WalletProviderItem({
    required this.icon,
    required this.providerName,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 35,
          height: 35,
          margin: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.2),
            border: Border.all(color: iconColor, width: 0.5),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        const SizedBox(width: AppSpacing.lg),
        Text(providerName, style: AppTextStyles.bodyLarge),
      ],
    );
  }
}
