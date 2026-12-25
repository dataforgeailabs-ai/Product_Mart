class ApiConfig {
  static const String baseUrl = 'https://api.mistygo.in/api';
  static const String login = '$baseUrl/token/';
  static const String refreshToken = '$baseUrl/token/refresh/';
  static const String register = '$baseUrl/accounts/register/';
  static const String currentUser = '$baseUrl/accounts/me/';

  static const String registerDevice =
      '$baseUrl/notifications/register-device/';
  static const String unregisterDevice =
      '$baseUrl/notifications/unregister-device/';

  static const String notifications = '$baseUrl/notifications/';
  static const String notificationUnreadCount =
      '$notifications'
      'unread-count/';
  static const String notificationReadAll =
      '$notifications'
      'read-all/';
  static const String notificationBulkDelete =
      '$notifications'
      'bulk-delete/';
  static const String notificationDeleteAll =
      '$notifications'
      'all/';

  static String notificationRead(int id) => '$notifications$id/read/';
  static String notificationDetail(int id) => '$notifications$id/';

  static const String products = '$baseUrl/products/';
  static const String categories = '$baseUrl/products/categories/';
  static const String foodItems = '$baseUrl/food/items/';
  static const String foodCategories = '$baseUrl/food/categories/';
  static const String foodManagementItems = '$baseUrl/food/manage/items/';

  static const String myHotel = '$baseUrl/accounts/my-hotel/';
  static const String cart = '$baseUrl/cart/';
  static const String orders = '$baseUrl/orders/';
  static const String manageUsers = '$baseUrl/accounts/manage-users/';
  static const String restaurantPartnerRequests =
      '$baseUrl/hotels/restaurant-partner-requests/';
}
