import 'package:budget_wise/accounts/data/data_source/account_constants.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';

import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:budget_wise/shared/data/services/bottom_sheet_service.dart';
import 'package:budget_wise/shared/widgets/currency_picker_bottom_sheet.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class CurrencyPrefix extends StatelessWidget {
  final ValueNotifier<String?> selectedCurrencyNotifier;
  final bool isSettingsTile;
  final Color selectionColor;
  final bool usePageNavigation;
  final bool hasError;
  final VoidCallback? onPickerClosed;
  final Color? currencyIconBackgroundColor;
  final ValueNotifier<String>? currencyTitleNotifier;
  final ValueNotifier<IconData>? currencyIconNotifier;
  final ValueNotifier<bool>? currencyIsSelectedNotifier;

  const CurrencyPrefix({
    super.key,
    required this.selectedCurrencyNotifier,
    this.selectionColor = AppColors.primaryAccent,
    this.usePageNavigation = false,
    this.hasError = false,
    this.onPickerClosed,
    this.currencyIconBackgroundColor,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
  }) : isSettingsTile = false;

  const CurrencyPrefix.settings({
    super.key,
    required this.selectedCurrencyNotifier,
    this.selectionColor = AppColors.primaryAccent,
    this.usePageNavigation = false,
    this.hasError = false,
    this.onPickerClosed,
    this.currencyIconBackgroundColor,
    this.currencyTitleNotifier,
    this.currencyIconNotifier,
    this.currencyIsSelectedNotifier,
  }) : isSettingsTile = true;

  void _onCurrencySelected(
    IconData selectedIcon,
    String selectedTitle,
    bool isSelected,
    String? selectedCurrencyCode,
  ) {
    titleNotifier.value = selectedTitle;
    iconNotifier.value = selectedIcon;
    isSelectedNotifier.value = isSelected;
    selectedCurrencyNotifier.value = selectedCurrencyCode;
  }

  ValueNotifier<String> get titleNotifier =>
      currencyTitleNotifier ??
      ValueNotifier(selectedCurrencyNotifier.value ?? '');
  ValueNotifier<IconData> get iconNotifier =>
      currencyIconNotifier ?? ValueNotifier(PhosphorIconsRegular.deviceMobile);
  ValueNotifier<bool> get isSelectedNotifier =>
      currencyIsSelectedNotifier ?? ValueNotifier(false);

  @override
  Widget build(BuildContext context) {
    final defaultCurrency = context.select<SettingsBloc, String>(
      (bloc) => bloc.state.currencySymbol,
    );
    return GestureDetector(
      onTap: () async {
        if (usePageNavigation) {
          await Navigator.of(context).push(
            BottomSheetService.pageRoute(
              child: (context) {
                final scrollController = PrimaryScrollController.of(context);
                return _CurrencySelectionScreen(
                  onCurrencySelect: _onCurrencySelected,
                  iconColor: selectionColor,
                  scrollController: scrollController,
                );
              },
            ),
          );
        } else {
          await showModalBottomSheet(
            context: context,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            isScrollControlled: true,
            builder: (context) => CurrencyPickerBottomSheet(
              selectedCurrency:
                  selectedCurrencyNotifier.value ?? defaultCurrency,
              selectionColor: selectionColor,
              onCurrencySelected: (currency) {
                selectedCurrencyNotifier.value = currency;
                if (isSettingsTile) {
                  context.read<SettingsBloc>().add(
                    SettingsEventUpdateDefaultCurrency(
                      newDefaultCurrency: selectedCurrencyNotifier.value!,
                    ),
                  );
                }
              },
            ),
          );
        }
        if (context.mounted) onPickerClosed?.call();
      },
      child: Container(
        margin: const EdgeInsets.all(8),
        padding: isSettingsTile
            ? const EdgeInsets.symmetric(vertical: AppSpacing.sm)
            : null,
        width: 80,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
          border: Border.all(
            color: hasError ? AppColors.danger : AppColors.borderColor,
          ),
        ),
        child: ValueListenableBuilder<String?>(
          valueListenable: selectedCurrencyNotifier,
          builder: (context, selectedCurrency, child) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  selectedCurrency?.isNotEmpty == true
                      ? selectedCurrency!
                      : defaultCurrency,
                  style: AppTextStyles.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  PhosphorIconsBold.caretDown,
                  size: 14,
                  color: AppColors.textSecondary,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CurrencySelectionScreen extends StatefulWidget {
  final Function(IconData, String, bool, String?) onCurrencySelect;
  final Color iconColor;
  final ScrollController scrollController;

  const _CurrencySelectionScreen({
    required this.onCurrencySelect,
    required this.iconColor,
    required this.scrollController,
  });

  @override
  State<_CurrencySelectionScreen> createState() =>
      _CurrencySelectionScreenState();
}

class _CurrencySelectionScreenState extends State<_CurrencySelectionScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryBackground,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BottomSheetService.header(title: context.l10n.selectCurrency),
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
                            children: AccountConstants
                                .supportedCurrencies
                                .entries
                                .toList()
                                .asMap()
                                .entries
                                .map((entry) {
                                  final index = entry.key;
                                  final currencyEntry = entry.value;
                                  final flag = currencyEntry.key;
                                  final code = currencyEntry.value.keys.first;
                                  final name = currencyEntry.value.values.first;
                                  final isLastItem =
                                      index ==
                                      AccountConstants
                                              .supportedCurrencies
                                              .length -
                                          1;
                                  return Column(
                                    children: [
                                      GestureDetector(
                                        onTap: () {
                                          widget.onCurrencySelect(
                                            PhosphorIconsRegular.deviceMobile,
                                            code,
                                            true,
                                            code,
                                          );
                                          Navigator.of(context).pop();
                                        },
                                        behavior: HitTestBehavior.opaque,
                                        child: _CurrencyItem(
                                          flag: flag,
                                          code: code,
                                          name: name,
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
      ),
    );
  }
}

class _CurrencyItem extends StatelessWidget {
  final String flag;
  final String code;
  final String name;
  final Color iconColor;

  const _CurrencyItem({
    required this.flag,
    required this.code,
    required this.name,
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
          child: Text(flag, style: const TextStyle(fontSize: 20)),
        ),
        const SizedBox(width: AppSpacing.lg),
        Text(name, style: AppTextStyles.bodyLarge),
      ],
    );
  }
}
