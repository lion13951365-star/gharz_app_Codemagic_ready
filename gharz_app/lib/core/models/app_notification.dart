class AppNotification {
  AppNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.createdAt,
    this.type = NotificationType.info,
    this.read = false,
    this.audience = NotificationAudience.all,
  });

  final String id;
  final String title;
  final String message;
  final DateTime createdAt;
  final NotificationType type;
  bool read;
  final NotificationAudience audience;

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'message': message,
        'createdAt': createdAt.toIso8601String(),
        'type': type.name,
        'read': read,
        'audience': audience.name,
      };

  factory AppNotification.fromMap(Map<String, dynamic> map) => AppNotification(
        id: map['id'] as String? ?? '',
        title: map['title'] as String? ?? '',
        message: map['message'] as String? ?? '',
        createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ?? DateTime.now(),
        type: NotificationType.values.firstWhere(
          (e) => e.name == map['type'],
          orElse: () => NotificationType.info,
        ),
        read: map['read'] == true,
        audience: NotificationAudience.values.firstWhere(
          (e) => e.name == map['audience'],
          orElse: () => NotificationAudience.all,
        ),
      );
}

enum NotificationType { info, payment, loan, reminder }

enum NotificationAudience { all, manager, member }
