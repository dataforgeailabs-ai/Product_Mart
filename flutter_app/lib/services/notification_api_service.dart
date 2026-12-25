import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/user_notification.dart';
import 'authenticated_http_client.dart';

class NotificationApiException implements Exception {
  const NotificationApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class NotificationApiService {
  NotificationApiService({http.Client? client})
    : _client = client ?? AuthenticatedHttpClient.instance;

  final http.Client _client;
  static const _requestTimeout = Duration(seconds: 20);

  Future<UserNotificationPage> fetchNotifications({
    String? category,
    bool? read,
    int page = 1,
    int pageSize = 20,
  }) async {
    if (page < 1) {
      throw const NotificationApiException('Page must be at least 1.');
    }
    if (pageSize < 1) {
      throw const NotificationApiException('Page size must be at least 1.');
    }

    final uri = Uri.parse(ApiConfig.notifications).replace(
      queryParameters: {
        'category': ?category,
        'read': ?read?.toString(),
        'page': page.toString(),
        'page_size': pageSize.toString(),
      },
    );
    final response = await _request(() => _client.get(uri));
    final json = _decodeMap(response.body, 'notification list');
    final rawResults = json['results'];
    if (rawResults is! List) {
      throw const NotificationApiException(
        'The server returned an invalid notification list.',
      );
    }

    final count = _parseCount(json['count'], 'notification count');
    final notifications = <UserNotification>[];
    try {
      for (final item in rawResults) {
        if (item is! Map) {
          throw const FormatException(
            'A notification in the response is not an object.',
          );
        }
        notifications.add(
          UserNotification.fromJson(Map<String, dynamic>.from(item)),
        );
      }
    } on FormatException catch (error) {
      throw NotificationApiException(
        'The server returned invalid notification data: ${error.message}',
      );
    } on TypeError {
      throw const NotificationApiException(
        'The server returned invalid notification data.',
      );
    }

    return UserNotificationPage(
      notifications: notifications,
      totalCount: count,
      next: _parseOptionalLink(json['next'], 'next'),
      previous: _parseOptionalLink(json['previous'], 'previous'),
    );
  }

  Future<int> fetchUnreadCount() async {
    final response = await _request(
      () => _client.get(Uri.parse(ApiConfig.notificationUnreadCount)),
    );
    final json = _decodeMap(response.body, 'unread count');
    return _parseCount(json['unread_count'], 'unread count');
  }

  Future<UserNotification> markAsRead(int id) async {
    final response = await _request(
      () => _client.patch(
        Uri.parse(ApiConfig.notificationRead(id)),
        headers: const {'Content-Type': 'application/json'},
        body: '{}',
      ),
    );
    return _parseNotification(response.body);
  }

  Future<int> markAllAsRead() async {
    final response = await _request(
      () => _client.post(
        Uri.parse(ApiConfig.notificationReadAll),
        headers: const {'Content-Type': 'application/json'},
        body: '{}',
      ),
    );
    final json = _decodeMap(response.body, 'mark-all-read response');
    return _parseCount(json['updated_count'], 'updated count');
  }

  Future<int> deleteNotification(int id) async {
    final response = await _request(
      () => _client.delete(Uri.parse(ApiConfig.notificationDetail(id))),
    );
    final json = _decodeMap(response.body, 'delete response');
    return _parseCount(json['deleted_count'], 'deleted count');
  }

  Future<int> bulkDeleteNotifications(List<int> ids) async {
    final response = await _request(
      () => _client.post(
        Uri.parse(ApiConfig.notificationBulkDelete),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'ids': ids}),
      ),
    );
    final json = _decodeMap(response.body, 'bulk-delete response');
    return _parseCount(json['deleted_count'], 'deleted count');
  }

  Future<int> deleteAllNotifications() async {
    final response = await _request(
      () => _client.delete(Uri.parse(ApiConfig.notificationDeleteAll)),
    );
    final json = _decodeMap(response.body, 'delete-all response');
    return _parseCount(json['deleted_count'], 'deleted count');
  }

  Future<http.Response> _request(Future<http.Response> Function() send) async {
    late final http.Response response;
    try {
      response = await send().timeout(_requestTimeout);
    } on TimeoutException {
      throw const NotificationApiException(
        'The notification request timed out. Please try again.',
      );
    } on SocketException {
      throw const NotificationApiException(
        'Network unavailable. Check your connection and try again.',
      );
    } on http.ClientException {
      throw const NotificationApiException(
        'Network unavailable. Check your connection and try again.',
      );
    } on Exception catch (error) {
      throw NotificationApiException(
        error.toString().replaceFirst('Exception: ', ''),
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }

    final serverMessage = _messageFromResponse(response.body);
    if (response.statusCode == 401) {
      throw NotificationApiException(
        serverMessage ?? 'Your session has expired. Please sign in again.',
        statusCode: 401,
      );
    }
    if (response.statusCode == 403) {
      throw NotificationApiException(
        serverMessage ?? 'You do not have permission to do that.',
        statusCode: 403,
      );
    }
    if (response.statusCode == 404) {
      throw NotificationApiException(
        serverMessage ?? 'The requested notification was not found.',
        statusCode: 404,
      );
    }
    if (response.statusCode >= 500) {
      throw NotificationApiException(
        serverMessage ??
            'The server could not complete the notification request.',
        statusCode: response.statusCode,
      );
    }
    throw NotificationApiException(
      serverMessage ??
          'Notification request failed (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  UserNotification _parseNotification(String body) {
    final json = _decodeMap(body, 'notification');
    try {
      return UserNotification.fromJson(json);
    } on FormatException catch (error) {
      throw NotificationApiException(
        'The server returned invalid notification data: ${error.message}',
      );
    }
  }

  Map<String, dynamic> _decodeMap(String body, String responseName) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      throw NotificationApiException(
        'The server returned invalid $responseName JSON.',
      );
    }
    throw NotificationApiException(
      'The server returned an invalid $responseName response.',
    );
  }

  int _parseCount(dynamic value, String field) {
    if (value is int && value >= 0) return value;
    if (value is num && value >= 0 && value == value.roundToDouble()) {
      return value.toInt();
    }
    throw NotificationApiException('The server returned an invalid $field.');
  }

  String? _parseOptionalLink(dynamic value, String field) {
    if (value == null) return null;
    if (value is String) return value;
    throw NotificationApiException(
      'The server returned an invalid $field pagination link.',
    );
  }

  String? _messageFromResponse(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final detail = decoded['detail'];
        if (detail is String && detail.isNotEmpty) return detail;
        for (final value in decoded.values) {
          if (value is String && value.isNotEmpty) return value;
          if (value is List && value.isNotEmpty) {
            return value.first.toString();
          }
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
