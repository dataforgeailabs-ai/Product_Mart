import '../models/user_notification.dart';
import '../services/notification_api_service.dart';

class NotificationRepository {
  NotificationRepository({NotificationApiService? apiService})
    : _apiService = apiService ?? NotificationApiService();

  final NotificationApiService _apiService;

  Future<UserNotificationPage> fetchNotifications({
    String? category,
    bool? read,
    int page = 1,
    int pageSize = 20,
  }) {
    return _apiService.fetchNotifications(
      category: category,
      read: read,
      page: page,
      pageSize: pageSize,
    );
  }

  Future<int> fetchUnreadCount() => _apiService.fetchUnreadCount();

  Future<UserNotification> markAsRead(int id) => _apiService.markAsRead(id);

  Future<int> markAllAsRead() => _apiService.markAllAsRead();

  Future<int> deleteNotification(int id) => _apiService.deleteNotification(id);

  Future<int> bulkDeleteNotifications(List<int> ids) =>
      _apiService.bulkDeleteNotifications(ids);

  Future<int> deleteAllNotifications() => _apiService.deleteAllNotifications();
}
