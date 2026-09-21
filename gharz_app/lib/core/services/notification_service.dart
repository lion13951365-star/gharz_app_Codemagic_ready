import '../models/app_notification.dart';

/// Local notification/SMS facade for the current build.
/// A real SMS/push provider can replace this service in the backend stage.
class NotificationService {
  const NotificationService();

  Future<bool> sendSms({required String phone, required String message}) async {
    return phone.trim().isNotEmpty && message.trim().isNotEmpty;
  }

  AppNotification buildPreview({
    required String title,
    required String message,
    NotificationType type = NotificationType.info,
    NotificationAudience audience = NotificationAudience.all,
  }) => AppNotification(
        id: 'n-${DateTime.now().microsecondsSinceEpoch}',
        title: title,
        message: message,
        createdAt: DateTime.now(),
        type: type,
        audience: audience,
      );
}
