import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/models/exchange_rates_model.dart';
import '../data/repositories/currency_repository.dart';

class CurrencyBloc extends Cubit<ExchangeRatesModel?> {
  CurrencyBloc(CurrencyRepository repository)
    : super(repository.loadFromCache());

  double? convert({
    required double amount,
    required String from,
    required String to,
    double margin = 0.0,
  }) {
    if (!amount.isFinite) return null;
    final fromCurrency = from.toLowerCase();
    final toCurrency = to.toLowerCase();
    if (fromCurrency == toCurrency) return amount;

    final cached = state;
    if (cached == null) return null;

    final baseCurrency = cached.baseCurrency.toLowerCase();
    final fromRate = fromCurrency == baseCurrency
        ? 1.0
        : cached.rates[fromCurrency];
    final toRate = toCurrency == baseCurrency ? 1.0 : cached.rates[toCurrency];
    if (fromRate == null ||
        !fromRate.isFinite ||
        fromRate <= 0 ||
        toRate == null ||
        !toRate.isFinite ||
        toRate <= 0) {
      return null;
    }

    final result = amount / fromRate * toRate * (1 + margin / 100);
    return result.isFinite && result > 0 ? result : null;
  }
}
