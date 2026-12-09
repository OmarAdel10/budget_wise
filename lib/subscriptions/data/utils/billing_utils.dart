import 'package:budget_wise/subscriptions/data/models/billing_cycle.dart';
import 'subscription_receipt_key.dart';

class BillingUtils {
  static const paymentReceiptPrefix = subscriptionReceiptPrefix;

  /// The scheduled calendar date identifies the occurrence. The receipt itself
  /// uses the date when the payment was actually recorded.
  static String paymentReceiptId(String subscriptionId, DateTime due) {
    final month = due.month.toString().padLeft(2, '0');
    final day = due.day.toString().padLeft(2, '0');
    return '$paymentReceiptPrefix${Uri.encodeComponent(subscriptionId)}:'
        '${due.year}-$month-$day';
  }

  static bool isPaymentReceiptFor(String id, String subscriptionId) =>
      id.startsWith(
        '$paymentReceiptPrefix${Uri.encodeComponent(subscriptionId)}:',
      );

  static double monthlyEquivalent(double amount, BillingCycle cycle) =>
      switch (cycle) {
        BillingCycle.weekly => amount * 52 / 12,
        BillingCycle.monthly => amount,
        BillingCycle.quarterly => amount / 3,
        BillingCycle.halfYearly => amount / 6,
        BillingCycle.yearly => amount / 12,
      };

  /// Calculates the next billing date based on the [lastBillingDate],
  /// the [billingDay] (1-31) they signed up on, and the [cycle].
  ///
  /// Implements "snap-back" logic: if signed up on the 31st, it will trigger
  /// on the last day of the month for shorter months, and "snap back" to the
  /// 31st for longer months.
  static DateTime calculateNextBillingDate({
    required DateTime lastBillingDate,
    required int billingDay,
    required BillingCycle cycle,
  }) {
    switch (cycle) {
      case BillingCycle.weekly:
        return _nextWeek(lastBillingDate);
      case BillingCycle.monthly:
        return _addMonths(lastBillingDate, 1, billingDay);
      case BillingCycle.quarterly:
        return _addMonths(lastBillingDate, 3, billingDay);
      case BillingCycle.halfYearly:
        return _addMonths(lastBillingDate, 6, billingDay);
      case BillingCycle.yearly:
        return _addMonths(lastBillingDate, 12, billingDay);
    }
  }

  static DateTime _nextWeek(DateTime from) =>
      _atCalendarDate(from, from.year, from.month, from.day + 7);

  static DateTime _atCalendarDate(DateTime from, int year, int month, int day) {
    final create = from.isUtc ? DateTime.utc : DateTime.new;
    return create(
      year,
      month,
      day,
      from.hour,
      from.minute,
      from.second,
      from.millisecond,
      from.microsecond,
    );
  }

  static DateTime _addMonths(DateTime from, int monthsToAdd, int originalDay) {
    int year = from.year;
    int month = from.month + monthsToAdd;

    // Adjust year if month overflows 12
    while (month > 12) {
      month -= 12;
      year++;
    }

    // Find the last day of the target month
    int lastDayOfTargetMonth = DateTime(year, month + 1, 0).day;

    // Snap to the last day if originalDay doesn't exist in target month
    final day = originalDay.clamp(1, lastDayOfTargetMonth);

    return _atCalendarDate(from, year, month, day);
  }

  /// Checks if a subscription is overdue.
  static bool isOverdue(DateTime nextBillingDate) {
    final now = DateTime.now();
    return !now.isBefore(nextBillingDate);
  }

  /// Returns the number of days until the next billing date.
  static int daysUntil(DateTime nextBillingDate) {
    final now = DateTime.now();
    final difference = nextBillingDate.difference(now).inDays;
    return difference < 0 ? 0 : difference;
  }
}
