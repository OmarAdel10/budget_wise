import '../data/models/transaction_input_mode.dart';

sealed class SettingsEvent {
  const SettingsEvent();
}

class SettingsEventUpdateInputMode extends SettingsEvent {
  final TransactionInputMode mode;
  const SettingsEventUpdateInputMode(this.mode);
}

class SettingsEventLocalAuth extends SettingsEvent {
  const SettingsEventLocalAuth();
}

class SettingsEventLanguageChange extends SettingsEvent {
  final String language;
  const SettingsEventLanguageChange(this.language);
}

class SettingsEventOnBoardingFinished extends SettingsEvent {
  const SettingsEventOnBoardingFinished();
}

class SettingsEventLoggedIn extends SettingsEvent {
  const SettingsEventLoggedIn();
}

class SettingsEventLoggedOut extends SettingsEvent {
  const SettingsEventLoggedOut();
}

class SettingsEventUpdateLastForegroundActivityDateTime extends SettingsEvent {
  final DateTime? dateTime;
  const SettingsEventUpdateLastForegroundActivityDateTime(this.dateTime);
}

class SettingsEventUpdateDefaultCurrency extends SettingsEvent {
  final String newDefaultCurrency;

  const SettingsEventUpdateDefaultCurrency({required this.newDefaultCurrency});
}

class SettingsEventUpdatePasscode extends SettingsEvent {
  final String? passcode;
  const SettingsEventUpdatePasscode(this.passcode);
}

class SettingsEventToggleBiometrics extends SettingsEvent {
  const SettingsEventToggleBiometrics();
}

class SettingsEventBankMarginChanged extends SettingsEvent {
  final double bankMargin;
  const SettingsEventBankMarginChanged(this.bankMargin);
}

class SettingsEventToggleAllNotifications extends SettingsEvent {
  const SettingsEventToggleAllNotifications();
}

class SettingsEventToggleSmsNotifications extends SettingsEvent {
  const SettingsEventToggleSmsNotifications();
}

class SettingsEventToggleSubscriptionNotifications extends SettingsEvent {
  const SettingsEventToggleSubscriptionNotifications();
}

class SettingsEventToggleSavingsNotifications extends SettingsEvent {
  const SettingsEventToggleSavingsNotifications();
}

class SettingsEventToggleCategoryBudgetNotifications extends SettingsEvent {
  const SettingsEventToggleCategoryBudgetNotifications();
}

class SettingsEventToggleDailyReminderNotifications extends SettingsEvent {
  const SettingsEventToggleDailyReminderNotifications();
}

class SettingsEventSyncAccountsSnapshot extends SettingsEvent {
  final List<Map<String, dynamic>> accounts;
  const SettingsEventSyncAccountsSnapshot(this.accounts);
}

class SettingsEventSyncSavingsSnapshot extends SettingsEvent {
  final List<Map<String, dynamic>> savings;
  const SettingsEventSyncSavingsSnapshot(this.savings);
}

class SettingsEventChangeRecentTransactionCount extends SettingsEvent {
  final int newCount;
  const SettingsEventChangeRecentTransactionCount(this.newCount);
}

class SettingsEventToggleMerchantRules extends SettingsEvent {
  const SettingsEventToggleMerchantRules();
}

class SettingsEventUpdateHomeFilterAccount extends SettingsEvent {
  final String? accountId;
  const SettingsEventUpdateHomeFilterAccount(this.accountId);
}

class SettingsEventUpdateMonthStartDay extends SettingsEvent {
  final int day;
  const SettingsEventUpdateMonthStartDay(this.day);
}

class SettingsEventUpdateWeekStartDay extends SettingsEvent {
  final int day;
  const SettingsEventUpdateWeekStartDay(this.day);
}

class SettingsEventToggleCardExpiryReminders extends SettingsEvent {
  const SettingsEventToggleCardExpiryReminders();
}

class SettingsEventUpdateLocalProfileName extends SettingsEvent {
  final String name;
  const SettingsEventUpdateLocalProfileName(this.name);
}
