import 'dart:async';
import 'dart:developer';
import 'package:budget_wise/notifications/data/repositories/notification_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'notification_event.dart';
import 'notification_state.dart';

class NotificationBloc extends Bloc<NotificationEvent, NotificationState> {
  StreamSubscription<String?>? _payloadSubscription;

  NotificationBloc() : super(const NotificationInitial()) {
    on<NotificationPayloadReceived>(_onPayloadReceived);
    on<NotificationHandled>(_onHandled);

    _listenToPayloads();
    _checkInitialPayload();
  }

  void _onPayloadReceived(
    NotificationPayloadReceived event,
    Emitter<NotificationState> emit,
  ) {
    emit(NotificationPending(event.payload));
  }

  void _onHandled(NotificationHandled event, Emitter<NotificationState> emit) {
    emit(const NotificationInitial());
  }

  void _listenToPayloads() {
    _payloadSubscription?.cancel();
    _payloadSubscription = NotificationRepository.payloadStream.listen((
      payload,
    ) {
      if (!isClosed && payload != null && payload.isNotEmpty) {
        add(NotificationPayloadReceived(payload));
      }
    });
  }

  Future<void> _checkInitialPayload() async {
    try {
      final details = await NotificationRepository.notifications
          .getNotificationAppLaunchDetails();
      final payload = details?.notificationResponse?.payload;
      if (!isClosed &&
          (details?.didNotificationLaunchApp ?? false) &&
          payload != null &&
          payload.isNotEmpty) {
        add(NotificationPayloadReceived(payload));
      }
    } catch (error, stackTrace) {
      log(
        'Could not read notification launch details',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  @override
  Future<void> close() async {
    final cancellation = _payloadSubscription?.cancel();
    await super.close();
    await cancellation;
  }
}
