import 'package:budget_wise/currency_conversions/view_model/currency_bloc.dart';
import 'package:budget_wise/l10n/l10n_extension.dart';
import 'package:budget_wise/settings/view_model/settings_view_model.dart';
import 'package:budget_wise/shared/constants/colors.dart';
import 'package:budget_wise/shared/constants/spacing.dart';
import 'package:budget_wise/shared/constants/text_styles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

class CurrencyConversionPreview extends StatelessWidget {
  final double amount;
  final String fromCurrency;
  final String toCurrency;

  const CurrencyConversionPreview({
    super.key,
    required this.amount,
    required this.fromCurrency,
    required this.toCurrency,
  });

  @override
  Widget build(BuildContext context) {
    if (fromCurrency == toCurrency || amount <= 0) {
      return const SizedBox.shrink();
    }

    final currencyBloc = context.watch<CurrencyBloc>();
    final bankMargin = context.select(
      (SettingsBloc bloc) => bloc.state.model.bankMargin,
    );
    final estimate = currencyBloc.convert(
      amount: amount,
      from: fromCurrency,
      to: toCurrency,
      margin: bankMargin,
    );
    final cached = currencyBloc.state;
    final title = estimate == null || cached == null
        ? context.l10n.conversionError
        : '${context.l10n.cachedExchangeRate} · ${MaterialLocalizations.of(context).formatCompactDate(cached.lastFetched.toLocal())}';
    final formatter = NumberFormat.currency(
      locale: Localizations.localeOf(context).toString(),
      symbol: '',
      decimalDigits: 2,
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Row(
        children: [
          Icon(
            estimate == null
                ? PhosphorIconsRegular.warning
                : PhosphorIconsRegular.currencyCircleDollar,
            color: AppColors.textSecondary,
            size: 20,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodySmall),
                if (estimate != null)
                  Text(
                    '${formatter.format(estimate)} $toCurrency',
                    style: AppTextStyles.bodyLarge,
                  ),
                Text(
                  context.l10n.voiceCurrencyMismatch,
                  style: AppTextStyles.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
