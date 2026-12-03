import 'dart:developer';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:budget_wise/settings/data/models/settings_model.dart';
import 'package:budget_wise/settings/data/repositories/settings_repository.dart';
import 'package:budget_wise/settings/view_model/settings_event.dart';
import 'package:budget_wise/settings/view_model/settings_state.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';
import 'package:intl/intl.dart';

class SettingsBloc extends HydratedBloc<SettingsEvent, SettingsState> {
  final SettingsRepository settingsRepository;
  Future<void> _notificationScheduleUpdate = Future<void>.value();

  SettingsBloc({required this.settingsRepository})
    : super(
        SettingsInitial(
          SettingsModel(),
          _getCurrencyName(SettingsModel().defaultCurrency),
        ),
      ) {
    // Initial sync of notification settings to Repository/Snapshots
    settingsRepository.saveNotificationSettings(state.model);

    on<SettingsEventUpdateLocalProfileName>((event, emit) {
      final name = event.name.trim();
      if (name == state.model.localProfileName) return;

      final model = state.model.copyWith(localProfileName: name);
      emit(SettingsStateSuccess(model, state.currencySymbol));
    });

    on<SettingsEventLocalAuth>((event, emit) {
      final newModel = state.model.copyWith(
        localAuthEnabled: !state.model.localAuthEnabled,
      );
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventLanguageChange>((event, emit) {
      final newModel = state.model.copyWith(language: event.language);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventOnBoardingFinished>((event, emit) {
      final newModel = state.model.copyWith(isOnboardingCompleted: true);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventLoggedIn>((event, emit) {
      final newModel = state.model.copyWith(hasLoggedIn: true);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventLoggedOut>((event, emit) {
      final newModel = state.model.copyWith(hasLoggedIn: false);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventUpdateLastForegroundActivityDateTime>((event, emit) {
      final newModel = state.model.copyWith(
        lastForegroundActivityDateTime: event.dateTime,
      );
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventUpdateDefaultCurrency>((event, emit) {
      final newModel = state.model.copyWith(
        defaultCurrency: event.newDefaultCurrency,
      );
      emit(
        SettingsStateSuccess(
          newModel,
          _getCurrencyName(newModel.defaultCurrency),
        ),
      );
    });

    on<SettingsEventUpdatePasscode>((event, emit) {
      final newModel = state.model.copyWith(passcode: event.passcode);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleBiometrics>((event, emit) {
      final newModel = state.model.copyWith(
        useBiometrics: !state.model.useBiometrics,
      );
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventBankMarginChanged>((event, emit) {
      final newModel = state.model.copyWith(bankMargin: event.bankMargin);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleAllNotifications>((event, emit) async {
      final newModel = state.model.copyWith(
        allNotificationsEnabled: !state.model.allNotificationsEnabled,
      );
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
      await _reconcileNotificationSchedule(
        cancelAll: !newModel.allNotificationsEnabled,
      );
    }, transformer: (events, mapper) => events.asyncExpand(mapper));

    on<SettingsEventToggleSmsNotifications>((event, emit) {
      final newModel = state.model.copyWith(
        smsNotificationsEnabled: !state.model.smsNotificationsEnabled,
      );
      if (!newModel.smsNotificationsEnabled) {
        NotificationRepository.cancelNotificationsInRange(
          NotificationRepository.smsRangeStart,
          NotificationRepository.smsRangeEnd,
        );
      }
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleSubscriptionNotifications>((event, emit) {
      final newModel = state.model.copyWith(
        subscriptionNotificationsEnabled:
            !state.model.subscriptionNotificationsEnabled,
      );
      if (!newModel.subscriptionNotificationsEnabled) {
        NotificationRepository.cancelNotificationsInRange(
          NotificationRepository.subsRangeStart,
          NotificationRepository.subsRangeEnd,
        );
      }
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleSavingsNotifications>((event, emit) {
      final newModel = state.model.copyWith(
        savingsNotificationsEnabled: !state.model.savingsNotificationsEnabled,
      );
      if (!newModel.savingsNotificationsEnabled) {
        NotificationRepository.cancelNotificationsInRange(
          NotificationRepository.savingsRangeStart,
          NotificationRepository.savingsRangeEnd,
        );
      }
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleCategoryBudgetNotifications>((event, emit) {
      final newModel = state.model.copyWith(
        categoryBudgetNotificationsEnabled:
            !state.model.categoryBudgetNotificationsEnabled,
      );
      if (!newModel.categoryBudgetNotificationsEnabled) {
        NotificationRepository.cancelNotificationsInRange(
          NotificationRepository.categoriesRangeStart,
          NotificationRepository.categoriesRangeEnd,
        );
      }
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleDailyReminderNotifications>((event, emit) async {
      final newModel = state.model.copyWith(
        dailyReminderNotificationsEnabled:
            !state.model.dailyReminderNotificationsEnabled,
      );
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
      await reconcileDailyReminder();
    });

    on<SettingsEventToggleCardExpiryReminders>((event, emit) {
      final newModel = state.model.copyWith(
        cardExpiryRemindersEnabled: !state.model.cardExpiryRemindersEnabled,
      );
      settingsRepository.saveNotificationSettings(newModel);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventSyncAccountsSnapshot>((event, emit) async {
      await settingsRepository.syncAccountsSnapshot(event.accounts);
    });

    on<SettingsEventSyncSavingsSnapshot>((event, emit) async {
      await settingsRepository.syncSavingsSnapshot(event.savings);
    });

    on<SettingsEventUpdateInputMode>((event, emit) {
      final newModel = state.model.copyWith(transactionInputMode: event.mode);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventChangeRecentTransactionCount>((event, emit) {
      final newModel = state.model.copyWith(
        recentTransactionDisplayedCount: event.newCount,
      );
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventToggleMerchantRules>((event, emit) {
      final newModel = state.model.copyWith(
        merchantRulesEnabled: !state.model.merchantRulesEnabled,
      );
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventUpdateHomeFilterAccount>((event, emit) {
      final newModel = state.model.copyWith(
        homeFilterAccountId: event.accountId,
        clearHomeFilterAccountId: event.accountId == null,
      );
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventUpdateMonthStartDay>((event, emit) {
      final newModel = state.model.copyWith(monthStartDay: event.day);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });

    on<SettingsEventUpdateWeekStartDay>((event, emit) {
      final newModel = state.model.copyWith(weekStartDay: event.day);
      emit(SettingsStateSuccess(newModel, state.currencySymbol));
    });
  }

  Future<void> reconcileDailyReminder() => _reconcileNotificationSchedule();

  Future<void> _reconcileNotificationSchedule({bool cancelAll = false}) {
    // A disable must finish canceling before a later enable schedules again.
    _notificationScheduleUpdate = _notificationScheduleUpdate
        .then((_) async {
          if (cancelAll) {
            await NotificationRepository.notificationInit();
            await NotificationRepository.notifications.cancelAll();
            return;
          }

          const reminderId = NotificationRepository.dailyReminderRangeStart;
          final settings = state.model;
          if (!settings.allNotificationsEnabled ||
              !settings.dailyReminderNotificationsEnabled ||
              !await NotificationRepository.isPermissionGranted()) {
            await NotificationRepository.cancelNotificationById(reminderId);
            return;
          }

          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day, 20);
          final nextReminder = today.isAfter(now)
              ? today
              : DateTime(now.year, now.month, now.day + 1, 20);
          await NotificationRepository.scheduleDailyNotification(
            channelId: 'daily_reminders',
            channelName: 'Daily Reminders',
            channelDescription: 'Daily reminder to log transactions',
            id: reminderId,
            title: 'Time to Log Your Transactions',
            body:
                "Don't forget to log your daily expenses to keep your budget on track!",
            scheduledDate: nextReminder,
            payload: 'nav_transactions',
          );
        })
        .onError((error, stackTrace) {
          log(
            'Failed to reconcile notification schedule',
            error: error,
            stackTrace: stackTrace,
          );
        });
    return _notificationScheduleUpdate;
  }

  static String _getCurrencyName(String currencyCode) {
    return NumberFormat.simpleCurrency(name: currencyCode).currencyName!;
  }

  @override
  SettingsState? fromJson(Map<String, dynamic> json) {
    try {
      final model = SettingsModel.fromMap(
        json['settingsModel'] as Map<String, dynamic>,
      );
      // Ensure snapshots are updated after loading from Hydrated storage
      settingsRepository.saveNotificationSettings(model);
      return SettingsStateSuccess(
        model,
        _getCurrencyName(model.defaultCurrency),
      );
    } catch (e) {
      log('Error During Serialization: $e');
      return null;
    }
  }

  @override
  Map<String, dynamic>? toJson(SettingsState state) {
    try {
      return {'settingsModel': state.model.toMap()};
    } catch (e) {
      log('Error During Deserialization: $e');
      return null;
    }
  }
}
