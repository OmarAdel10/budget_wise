import 'dart:math';
import 'dart:async';
import 'package:budget_wise/accounts/data/models/account_model.dart';
import 'package:budget_wise/shared/utils/app_toast.dart';
import 'package:budget_wise/shared/widgets/account_dropdown.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/buckets/data/models/saving_goal_model.dart';
import 'package:budget_wise/buckets/view_model/buckets_view_model.dart';
import 'package:budget_wise/buckets/view_model/buckets_event.dart';
import 'package:budget_wise/buckets/view/widgets/savings_mode_toggle.dart';
import 'package:budget_wise/buckets/view/widgets/goal_name_input.dart';
import 'package:budget_wise/buckets/view/widgets/target_amount_input.dart';
import 'package:budget_wise/buckets/view/widgets/target_days_input.dart';
import 'package:budget_wise/buckets/view/widgets/calculation_method_grid.dart';
import 'package:budget_wise/buckets/view/widgets/target_date_display.dart';
import 'package:budget_wise/buckets/view/widgets/savings_color_picker.dart';
import 'package:budget_wise/buckets/view/widgets/savings_info_section.dart';
import 'package:budget_wise/buckets/view/widgets/constant_amount_input.dart';
import 'package:budget_wise/shared/widgets/custom_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../shared/constants/colors.dart';
import '../../../shared/constants/spacing.dart';
import '../../../shared/constants/text_styles.dart';

class EditSavingGoalScreen extends StatefulWidget {
  static const String routeName = '/edit-saving-goal';
  final SavingGoalModel goal;

  const EditSavingGoalScreen({super.key, required this.goal});

  @override
  State<EditSavingGoalScreen> createState() => _EditSavingGoalScreenState();
}

class _EditSavingGoalScreenState extends State<EditSavingGoalScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  late final ValueNotifier<String?> _sourceAccount;
  late final TextEditingController _nameController;
  late final TextEditingController _amountController;
  late final TextEditingController _daysController;
  late final TextEditingController _constantController;

  final FocusNode _amountFocusNode = FocusNode();
  final FocusNode _daysFocusNode = FocusNode();

  late final ValueNotifier<DateTime> _targetDateNotifier;
  late final ValueNotifier<bool> _isByAmountNotifier;
  late final ValueNotifier<SavingGoalMethod> _selectedMethodNotifier;
  late final ValueNotifier<double> _targetAmountNotifier;
  late final ValueNotifier<int> _targetDaysNotifier;

  final ValueNotifier<String?> _selectedCurrency = ValueNotifier(null);
  final ValueNotifier<Color> _selectedColor = ValueNotifier(Color(0xFF4CAF50));

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    _sourceAccount = ValueNotifier(
      goal.sourceAccountId.isEmpty ? null : goal.sourceAccountId,
    );
    _nameController = TextEditingController(text: goal.name);
    _amountController = TextEditingController(
      text: NumberFormat('#,###.##').format(goal.targetAmount),
    );
    _daysController = TextEditingController(text: goal.targetDays.toString());
    _constantController = TextEditingController(
      text: goal.constantAmount?.toString() ?? '',
    );

    _targetDateNotifier = ValueNotifier(goal.targetDate);
    _isByAmountNotifier = ValueNotifier(true);
    _selectedMethodNotifier = ValueNotifier(goal.method);
    _targetAmountNotifier = ValueNotifier(goal.targetAmount);
    _targetDaysNotifier = ValueNotifier(goal.targetDays);

    _selectedCurrency.value = goal.currency;
    _selectedColor.value = Color(goal.colorValue);

    _daysFocusNode.addListener(() {
      if (!_daysFocusNode.hasFocus && !_isByAmountNotifier.value) {
        _calculateDateFromDays();
      }
    });
  }

  void _calculateDateFromDays() {
    final days = int.tryParse(_daysController.text) ?? 0;
    if (days > 0) {
      _targetDateNotifier.value = DateTime.now().add(Duration(days: days));
      _updateCalculations();
    }
  }

  void _updateCalculations() {
    if (_selectedMethodNotifier.value == SavingGoalMethod.custom) {
      _targetAmountNotifier.value =
          double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;
      final days = int.tryParse(_daysController.text) ?? 0;
      if (days > 0 && days != _targetDaysNotifier.value) {
        _targetDateNotifier.value = widget.goal.createdAt.add(
          Duration(days: days),
        );
      }
      _targetDaysNotifier.value = days;
      return;
    }

    if (_isByAmountNotifier.value) {
      final amount =
          double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;
      _targetAmountNotifier.value = amount;
      if (amount > 0) {
        int days = 0;
        if (_selectedMethodNotifier.value == SavingGoalMethod.defaultPattern) {
          days = ((-1 + sqrt(1 + 8 * amount)) / 2).ceil();
        } else if (_selectedMethodNotifier.value ==
            SavingGoalMethod.doublePattern) {
          days = ((-1 + sqrt(1 + 4 * amount)) / 2).ceil();
        } else if (_selectedMethodNotifier.value == SavingGoalMethod.constant) {
          final constant = double.tryParse(_constantController.text) ?? 1.0;
          days = (amount / (constant > 0 ? constant : 1.0)).ceil();
        }
        _daysController.text = days.toString();
        _targetDaysNotifier.value = days;
        _targetDateNotifier.value = DateTime.now().add(Duration(days: days));
      }
    } else {
      final days = int.tryParse(_daysController.text) ?? 0;
      _targetDaysNotifier.value = days;
      if (days > 0) {
        double amount = 0;
        if (_selectedMethodNotifier.value == SavingGoalMethod.defaultPattern) {
          amount = (days * (days + 1)) / 2;
        } else if (_selectedMethodNotifier.value ==
            SavingGoalMethod.doublePattern) {
          amount = days * (days + 1);
        } else if (_selectedMethodNotifier.value == SavingGoalMethod.constant) {
          final constant = double.tryParse(_constantController.text) ?? 1.0;
          amount = days * constant;
        }
        _amountController.text = NumberFormat('#,###.##').format(amount);
        _targetAmountNotifier.value = amount;
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _daysController.dispose();
    _constantController.dispose();
    _amountFocusNode.dispose();
    _daysFocusNode.dispose();
    _selectedCurrency.dispose();
    _sourceAccount.dispose();
    _selectedColor.dispose();
    _targetDateNotifier.dispose();
    _isByAmountNotifier.dispose();
    _selectedMethodNotifier.dispose();
    _targetAmountNotifier.dispose();
    _targetDaysNotifier.dispose();
    super.dispose();
  }

  void _showHelpPopup(SavingGoalMethod method) {
    String title = "";
    String description = "";
    switch (method) {
      case SavingGoalMethod.defaultPattern:
        title = context.l10n.methodDefaultTitle;
        description = context.l10n.methodDefaultDesc;
        break;
      case SavingGoalMethod.constant:
        title = context.l10n.methodConstantTitle;
        description = context.l10n.methodConstantDesc;
        break;
      case SavingGoalMethod.doublePattern:
        title = context.l10n.methodDoubleTitle;
        description = context.l10n.methodDoubleDesc;
        break;
      case SavingGoalMethod.custom:
        title = context.l10n.methodCustomTitle;
        description = context.l10n.methodCustomDesc;
        break;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        ),
        title: Text(title, style: AppTextStyles.heading3),
        content: Text(description, style: AppTextStyles.bodyMedium),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.l10n.gotIt),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.primaryBackground,
      appBar: AppBar(
        backgroundColor: AppColors.primaryBackground,
        elevation: 0,
        title: Text(context.l10n.edit, style: AppTextStyles.heading2),
        leading: const BackButton(),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    SavingGoalModeToggle(
                      isByAmountNotifier: _isByAmountNotifier,
                      amountFocusNode: _amountFocusNode,
                      daysFocusNode: _daysFocusNode,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    GoalNameInput(controller: _nameController),
                    const SizedBox(height: AppSpacing.lg),
                    if (context.read<BucketsBloc>().canChangeSavingsSource(
                      widget.goal,
                    )) ...[
                      AccountDropdown(
                        selectedAccountId: _sourceAccount,
                        selectedCurrency: _selectedCurrency,
                        accountFilter: (account) =>
                            account.accountType != AccountType.gold &&
                            account.id != widget.goal.savingAccountId,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    TargetAmountInput(
                      isByAmountNotifier: _isByAmountNotifier,
                      selectedMethodNotifier: _selectedMethodNotifier,
                      controller: _amountController,
                      focusNode: _amountFocusNode,
                      selectedCurrencyNotifier: _selectedCurrency,
                      allowCurrencyChange: false,
                      onChanged: _updateCalculations,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TargetDaysInput(
                      isByAmountNotifier: _isByAmountNotifier,
                      selectedMethodNotifier: _selectedMethodNotifier,
                      controller: _daysController,
                      focusNode: _daysFocusNode,
                      onChanged: () {
                        if (!_isByAmountNotifier.value ||
                            _selectedMethodNotifier.value ==
                                SavingGoalMethod.custom) {
                          _updateCalculations();
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      context.l10n.calculationMethod,
                      style: AppTextStyles.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                  ]),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                sliver: CalculationMethodGrid(
                  selectedMethodNotifier: _selectedMethodNotifier,
                  onMethodSelected: (m) {
                    _selectedMethodNotifier.value = m;
                    _updateCalculations();
                  },
                  onHelp: _showHelpPopup,
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    ListenableBuilder(
                      listenable: _selectedMethodNotifier,
                      builder: (context, _) {
                        final method = _selectedMethodNotifier.value;
                        if (method != SavingGoalMethod.constant) {
                          return const SizedBox.shrink();
                        }
                        return ConstantAmountInput(
                          controller: _constantController,
                          onChanged: _updateCalculations,
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      context.l10n.targetDate,
                      style: AppTextStyles.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TargetDateDisplay(
                      targetDateNotifier: _targetDateNotifier,
                      isByAmountNotifier: _isByAmountNotifier,
                      selectedMethodNotifier: _selectedMethodNotifier,
                      onPickDate: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _targetDateNotifier.value,
                          firstDate: DateTime.now(),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          _targetDateNotifier.value = picked;
                          final diff =
                              picked.difference(DateTime.now()).inDays + 1;
                          _daysController.text = diff.toString();
                          _targetDaysNotifier.value = diff;
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    SavingGoalColorPicker(
                      selectedColorNotifier: _selectedColor,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    SavingGoalInfoSection(
                      isByAmountNotifier: _isByAmountNotifier,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    CustomButton(
                      text: context.l10n.saveChanges,
                      isLoading: _saving,
                      onPressed: _submit,
                    ),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_formKey.currentState!.validate()) {
      final amount = _targetAmountNotifier.value;
      final days = _targetDaysNotifier.value;

      if (!amount.isFinite || amount <= 0 || days <= 0) return;

      final updatedGoal = widget.goal.copyWith(
        name: _nameController.text.trim(),
        targetAmount: amount,
        targetDays: days,
        method: _selectedMethodNotifier.value,
        constantAmount: double.tryParse(_constantController.text),
        currency: _selectedCurrency.value!,
        targetDate: _targetDateNotifier.value,
        colorValue: _selectedColor.value.toARGB32(),
        updatedAt: DateTime.now(),
        sourceAccountId: _sourceAccount.value ?? widget.goal.sourceAccountId,
      );

      final completion = Completer<void>();
      setState(() => _saving = true);
      context.read<BucketsBloc>().add(
        BucketsEventEditGoal(model: updatedGoal, completer: completion),
      );
      try {
        await completion.future;
        if (mounted) Navigator.pop(context);
      } catch (_) {
        if (mounted) {
          AppToast.show(
            context,
            type: AppToastType.error,
            title: context.l10n.operationFailed,
          );
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
  }
}
