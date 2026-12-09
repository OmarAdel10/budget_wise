import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

NumberFormat statisticsMoney(BuildContext context, String currency) =>
    NumberFormat.currency(
      locale: Localizations.localeOf(context).toString(),
      name: currency,
      symbol: '$currency ',
    );

extension StatisticsCopy on BuildContext {
  bool get _isArabic => Localizations.localeOf(this).languageCode == 'ar';

  String get paidSubscriptions =>
      _isArabic ? 'الاشتراكات المدفوعة' : 'Paid subscriptions';

  String get savingsThisMonth =>
      _isArabic ? 'المدخرات هذا الشهر' : 'Saved this month';

  String get uncategorizedStatistics =>
      _isArabic ? 'بدون تصنيف' : 'Uncategorized';
}
