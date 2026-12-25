import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_supply_flutter/models/food_category.dart';
import 'package:hotel_supply_flutter/models/food_item.dart';
import 'package:hotel_supply_flutter/models/user_notification.dart';
import 'package:hotel_supply_flutter/repositories/notification_repository.dart';
import 'package:hotel_supply_flutter/screens/admin_dashboard_screen.dart';
import 'package:hotel_supply_flutter/screens/delivery_dashboard_screen.dart';
import 'package:hotel_supply_flutter/screens/home_screen.dart';
import 'package:hotel_supply_flutter/screens/notifications/notification_center_screen.dart';
import 'package:hotel_supply_flutter/services/food_service.dart';
import 'package:hotel_supply_flutter/services/notification_service.dart';
import 'package:hotel_supply_flutter/services/user_service.dart';
import 'package:hotel_supply_flutter/widgets/notification_bell.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final service = NotificationService.instance;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    service.clearAuthenticatedRole();
  });

  testWidgets('hides the badge when unread count is zero', (tester) async {
    service.setAuthenticatedRole('HOTEL');
    final repository = FakeNotificationRepository(counts: [0]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    expect(
      find.byKey(const ValueKey('notification-unread-badge')),
      findsNothing,
    );
    expect(repository.countCalls, 1);
  });

  testWidgets('shows the unread count badge', (tester) async {
    service.setAuthenticatedRole('ADMIN');
    final repository = FakeNotificationRepository(counts: [7]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    expect(find.text('7'), findsOneWidget);
  });

  testWidgets('caps counts above 99 at 99+', (tester) async {
    service.setAuthenticatedRole('DELIVERY');
    final repository = FakeNotificationRepository(counts: [135]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('bell opens the Notification Centre', (tester) async {
    service.setAuthenticatedRole('HOTEL');
    final repository = FakeNotificationRepository(counts: [1, 1]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notifications: 1 unread'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationCenterScreen), findsOneWidget);
    expect(find.text('You’re all caught up'), findsOneWidget);
  });

  testWidgets('refreshes unread count after returning from the centre', (
    tester,
  ) async {
    service.setAuthenticatedRole('HOTEL');
    final repository = FakeNotificationRepository(counts: [2, 2, 5]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Notifications: 2 unread'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('5'), findsOneWidget);
    expect(repository.countCalls, 3);
  });

  testWidgets('an unread-count API error does not crash the dashboard', (
    tester,
  ) async {
    service.setAuthenticatedRole('ADMIN');
    final repository = FakeNotificationRepository(failCount: true);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
    expect(find.byIcon(Icons.error), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('refreshes unread count after a foreground FCM event', (
    tester,
  ) async {
    service.setAuthenticatedRole('HOTEL');
    final repository = FakeNotificationRepository(counts: [1, 4]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();

    service.foregroundNotificationVersion.value++;
    await tester.pumpAndSettle();

    expect(find.text('4'), findsOneWidget);
    expect(repository.countCalls, 2);
  });

  testWidgets('logout/session clear removes account-specific badge state', (
    tester,
  ) async {
    service.setAuthenticatedRole('HOTEL');
    final repository = FakeNotificationRepository(counts: [8]);
    await tester.pumpWidget(_bellApp(repository));
    await tester.pumpAndSettle();
    expect(find.text('8'), findsOneWidget);

    service.clearAuthenticatedRole();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('notification-unread-badge')),
      findsNothing,
    );
    expect(repository.countCalls, 1);
  });

  testWidgets('Admin and Delivery dashboards include the bell', (tester) async {
    service.setAuthenticatedRole('ADMIN');
    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardScreen(
          notificationRepository: FakeNotificationRepository(counts: [0]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications: 0 unread'), findsOneWidget);

    service.setAuthenticatedRole('DELIVERY');
    await tester.pumpWidget(
      MaterialApp(
        home: DeliveryDashboardScreen(
          notificationRepository: FakeNotificationRepository(counts: [0]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifications: 0 unread'), findsOneWidget);
  });

  testWidgets('HomeScreen includes the bell for the authenticated HOTEL role', (
    tester,
  ) async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _FailFastHttpOverrides();
    FlutterSecureStorage.setMockInitialValues({'access_token': 'test-token'});
    service.setAuthenticatedRole('HOTEL');
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            foodService: _EmptyFoodService(),
            userService: _HotelUserService(),
            notificationRepository: FakeNotificationRepository(counts: [0]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications: 0 unread'), findsOneWidget);
    } finally {
      HttpOverrides.global = previousOverrides;
    }
  });
}

Widget _bellApp(FakeNotificationRepository repository) => MaterialApp(
  home: Scaffold(
    appBar: AppBar(actions: [NotificationBell(repository: repository)]),
    body: const SizedBox.expand(),
  ),
);

class FakeNotificationRepository implements NotificationRepository {
  FakeNotificationRepository({this.counts = const [0], this.failCount = false});

  final List<int> counts;
  final bool failCount;
  int countCalls = 0;

  @override
  Future<UserNotificationPage> fetchNotifications({
    String? category,
    bool? read,
    int page = 1,
    int pageSize = 20,
  }) async => const UserNotificationPage(
    notifications: [],
    totalCount: 0,
    next: null,
    previous: null,
  );

  @override
  Future<int> fetchUnreadCount() async {
    countCalls++;
    if (failCount) throw Exception('Unavailable');
    final index = countCalls - 1;
    return counts[index < counts.length ? index : counts.length - 1];
  }

  @override
  Future<UserNotification> markAsRead(int id) =>
      Future.error(UnimplementedError());

  @override
  Future<int> markAllAsRead() => Future.error(UnimplementedError());

  @override
  Future<int> deleteNotification(int id) => Future.error(UnimplementedError());

  @override
  Future<int> bulkDeleteNotifications(List<int> ids) =>
      Future.error(UnimplementedError());

  @override
  Future<int> deleteAllNotifications() => Future.error(UnimplementedError());
}

class _EmptyFoodService extends FoodService {
  @override
  Future<List<FoodItem>> getPublicFoodItems() async => [];

  @override
  Future<List<FoodCategory>> getFoodCategories() async => [];
}

class _HotelUserService extends UserService {
  @override
  Future<Map<String, dynamic>> getCurrentUser() async => {
    'role': 'HOTEL',
    'hotel': {'hotel_type': 'CUSTOMER_HOTEL'},
  };
}

class _FailFastHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    throw const SocketException('No network in widget tests.');
  }
}
