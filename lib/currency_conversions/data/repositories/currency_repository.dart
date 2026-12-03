import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/exchange_rates_model.dart';

class CurrencyRepository {
  static const _cacheKey = 'currency_rates_cache';
  final SharedPreferences _prefs;

  CurrencyRepository(this._prefs);

  ExchangeRatesModel? loadFromCache() {
    final cached = _prefs.getString(_cacheKey);
    if (cached == null) return null;

    try {
      return ExchangeRatesModel.fromMap(
        json.decode(cached) as Map<String, dynamic>,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }
}
