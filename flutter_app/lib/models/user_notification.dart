class UserNotification {
  const UserNotification({
    required this.id,
    required this.event,
    required this.category,
    required this.title,
    required this.body,
    required this.data,
    required this.readAt,
    required this.createdAt,
  });

  final int id;
  final String event;
  final String category;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isRead => readAt != null;

  factory UserNotification.fromJson(Map<String, dynamic> json) {
    final id = _parseId(json['id']);
    final event = _parseRequiredString(json, 'event');
    final category = _parseRequiredString(json, 'category');
    final title = _parseRequiredString(json, 'title');
    final body = _parseRequiredString(json, 'body');
    final rawData = json['data'];
    final data = switch (rawData) {
      null => <String, dynamic>{},
      Map value => _parseData(value),
      _ => throw const FormatException(
        'Notification data must be an object or null.',
      ),
    };
    final readAt = _parseOptionalDateTime(json['read_at'], 'read_at');
    final createdAt = _parseRequiredDateTime(json['created_at'], 'created_at');

    return UserNotification(
      id: id,
      event: event,
      category: category,
      title: title,
      body: body,
      data: data,
      readAt: readAt,
      createdAt: createdAt,
    );
  }

  static int _parseId(dynamic value) {
    if (value is int && value > 0) return value;
    if (value is num && value > 0 && value == value.roundToDouble()) {
      return value.toInt();
    }
    if (value is String) {
      final parsed = int.tryParse(value);
      if (parsed != null && parsed > 0) return parsed;
    }
    throw const FormatException('Notification ID is invalid.');
  }

  static String _parseRequiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is String) return value;
    throw FormatException('Notification $key is missing or invalid.');
  }

  static Map<String, dynamic> _parseData(Map value) {
    final result = <String, dynamic>{};
    for (final entry in value.entries) {
      if (entry.key is! String) {
        throw const FormatException('Notification data keys must be strings.');
      }
      result[entry.key as String] = entry.value;
    }
    return result;
  }

  static DateTime? _parseOptionalDateTime(dynamic value, String field) {
    if (value == null) return null;
    if (value is! String) {
      throw FormatException('Notification $field is invalid.');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Notification $field is invalid.');
    }
    return parsed;
  }

  static DateTime _parseRequiredDateTime(dynamic value, String field) {
    final parsed = _parseOptionalDateTime(value, field);
    if (parsed == null) {
      throw FormatException('Notification $field is missing.');
    }
    return parsed;
  }
}

class UserNotificationPage {
  const UserNotificationPage({
    required this.notifications,
    required this.totalCount,
    required this.next,
    required this.previous,
  });

  final List<UserNotification> notifications;
  final int totalCount;
  final String? next;
  final String? previous;
}
