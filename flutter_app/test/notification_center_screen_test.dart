import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_supply_flutter/models/user_notification.dart';
import 'package:hotel_supply_flutter/repositories/notification_repository.dart';
import 'package:hotel_supply_flutter/screens/notifications/notification_center_screen.dart';
import 'package:hotel_supply_flutter/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    NotificationService.instance.clearAuthenticatedRole();
  });

  Future<void> showScreen(
    WidgetTester tester,
    FakeNotificationRepository repository,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: NotificationCenterScreen(repository: repository)),
    );
    await tester.pump();
  }

  testWidgets('shows initial loading state', (tester) async {
    final gate = Completer<UserNotificationPage>();
    final repository = FakeNotificationRepository()..firstPageGate = gate;

    await showScreen(tester, repository);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    gate.complete(notificationPage([]));
    await tester.pumpAndSettle();
    expect(find.text('You’re all caught up'), findsOneWidget);
  });

  testWidgets('shows an empty state for an empty result', (tester) async {
    await showScreen(tester, FakeNotificationRepository());
    await tester.pumpAndSettle();

    expect(find.text('You’re all caught up'), findsOneWidget);
    expect(find.text('New notifications will appear here.'), findsOneWidget);
  });

  testWidgets('renders notification content and read state', (tester) async {
    final repository = FakeNotificationRepository(
      items: [
        notification(id: 1, title: 'Unread order'),
        notification(
          id: 2,
          title: 'Read product',
          category: 'PRODUCTS',
          readAt: DateTime.now(),
        ),
      ],
    );

    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    expect(find.text('Unread order'), findsOneWidget);
    expect(find.text('A notification body.'), findsNWidgets(2));
    expect(find.byKey(const ValueKey('notification-unread-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('notification-unread-2')), findsNothing);
    expect(find.byIcon(Icons.shopping_bag_outlined), findsOneWidget);
    expect(find.byIcon(Icons.inventory_2_outlined), findsOneWidget);
  });

  testWidgets('category filter fetches from the repository', (tester) async {
    final repository = FakeNotificationRepository();
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();

    expect(repository.lastCategory, 'ORDERS');
    expect(repository.lastPage, 1);
  });

  testWidgets('read-status filter fetches from the repository', (tester) async {
    final repository = FakeNotificationRepository();
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Unread'));
    await tester.pumpAndSettle();

    expect(repository.lastReadFilter, false);
    expect(repository.lastPage, 1);
  });

  testWidgets('marks a notification read and refreshes unread count', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [notification(id: 8, event: 'UNKNOWN_EVENT')],
    );
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Unread order'));
    await tester.pumpAndSettle();

    expect(repository.markedReadIds, [8]);
    expect(repository.unreadCountRequests, greaterThan(1));
    expect(find.byKey(const ValueKey('notification-unread-8')), findsNothing);
    expect(
      find.text('This notification can’t be opened right now.'),
      findsOneWidget,
    );
  });

  testWidgets('deletes one notification and refreshes unread count', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(items: [notification(id: 9)]);
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Delete notification'));
    await tester.pumpAndSettle();

    expect(repository.deletedIds, [9]);
    expect(find.text('Unread order'), findsNothing);
    expect(repository.unreadCountRequests, greaterThan(1));
  });

  testWidgets('selects loaded notifications and deletes them in bulk', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [
        notification(id: 10),
        notification(id: 11, title: 'Second order'),
      ],
    );
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Select notifications'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select loaded'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete selected notifications'));
    await tester.pumpAndSettle();

    expect(repository.bulkDeletedIds.single.toSet(), {10, 11});
    expect(find.text('Unread order'), findsNothing);
    expect(find.text('Second order'), findsNothing);
  });

  testWidgets('marks all notifications read', (tester) async {
    final repository = FakeNotificationRepository(
      items: [
        notification(id: 12),
        notification(id: 13, title: 'Another order'),
      ],
    );
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Mark all as read'));
    await tester.pumpAndSettle();

    expect(repository.markAllCalls, 1);
    expect(find.byKey(const ValueKey('notification-unread-12')), findsNothing);
    expect(find.byKey(const ValueKey('notification-unread-13')), findsNothing);
  });

  testWidgets('loads the next page and avoids duplicate notification IDs', (
    tester,
  ) async {
    final firstPageItems = List.generate(
      20,
      (index) => notification(id: index + 1, title: 'Order ${index + 1}'),
    );
    final repository = FakeNotificationRepository(
      items: firstPageItems,
      secondPage: notificationPage([
        notification(id: 20, title: 'Duplicate order'),
        notification(id: 21, title: 'Order 21'),
      ]),
    );
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Order 20'),
      500,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    expect(repository.requestedPages, contains(2));
    expect(find.text('Order 21'), findsOneWidget);
    expect(find.text('Duplicate order'), findsNothing);
  });

  testWidgets('shows an API error and retries successfully', (tester) async {
    final repository = FakeNotificationRepository(items: [notification(id: 14)])
      ..failNextListRequest = true;
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    expect(find.text('Notifications unavailable'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Unread order'), findsOneWidget);
  });

  testWidgets('unsupported event stays on the centre with a safe message', (
    tester,
  ) async {
    final repository = FakeNotificationRepository(
      items: [notification(id: 15, event: 'UNSUPPORTED')],
    );
    await showScreen(tester, repository);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Unread order'));
    await tester.pumpAndSettle();

    expect(find.byType(NotificationCenterScreen), findsOneWidget);
    expect(
      find.text('This notification can’t be opened right now.'),
      findsOneWidget,
    );
  });
}

class FakeNotificationRepository implements NotificationRepository {
  FakeNotificationRepository({this.items = const [], this.secondPage});

  List<UserNotification> items;
  UserNotificationPage? secondPage;
  Completer<UserNotificationPage>? firstPageGate;
  bool failNextListRequest = false;
  String? lastCategory;
  bool? lastReadFilter;
  int? lastPage;
  int unreadCountRequests = 0;
  int markAllCalls = 0;
  final List<int> markedReadIds = [];
  final List<int> deletedIds = [];
  final List<List<int>> bulkDeletedIds = [];
  final List<int> requestedPages = [];

  @override
  Future<UserNotificationPage> fetchNotifications({
    String? category,
    bool? read,
    int page = 1,
    int pageSize = 20,
  }) async {
    lastCategory = category;
    lastReadFilter = read;
    lastPage = page;
    requestedPages.add(page);
    if (failNextListRequest) {
      failNextListRequest = false;
      throw Exception('Notifications unavailable');
    }
    if (page == 1 && firstPageGate != null) return firstPageGate!.future;
    if (page == 2 && secondPage != null) return secondPage!;

    final filtered = items.where((item) {
      final categoryMatches = category == null || item.category == category;
      final readMatches = read == null || item.isRead == read;
      return categoryMatches && readMatches;
    }).toList();
    final result = notificationPage(filtered);
    if (page == 1 && secondPage != null) {
      return UserNotificationPage(
        notifications: result.notifications,
        totalCount: result.totalCount + secondPage!.notifications.length,
        next: '/api/notifications/?page=2',
        previous: null,
      );
    }
    return result;
  }

  @override
  Future<int> fetchUnreadCount() async {
    unreadCountRequests++;
    return items.where((item) => !item.isRead).length;
  }

  @override
  Future<UserNotification> markAsRead(int id) async {
    markedReadIds.add(id);
    final index = items.indexWhere((item) => item.id == id);
    final updated = withReadAt(items[index], DateTime.now());
    items[index] = updated;
    return updated;
  }

  @override
  Future<int> markAllAsRead() async {
    markAllCalls++;
    final now = DateTime.now();
    items = items.map((item) => withReadAt(item, now)).toList();
    return items.length;
  }

  @override
  Future<int> deleteNotification(int id) async {
    deletedIds.add(id);
    items.removeWhere((item) => item.id == id);
    return 1;
  }

  @override
  Future<int> bulkDeleteNotifications(List<int> ids) async {
    bulkDeletedIds.add(List.of(ids));
    items.removeWhere((item) => ids.contains(item.id));
    return ids.length;
  }

  @override
  Future<int> deleteAllNotifications() async {
    final length = items.length;
    items.clear();
    return length;
  }
}

UserNotificationPage notificationPage(List<UserNotification> items) =>
    UserNotificationPage(
      notifications: items,
      totalCount: items.length,
      next: null,
      previous: null,
    );

UserNotification notification({
  required int id,
  String title = 'Unread order',
  String event = 'ORDER_CONFIRMED',
  String category = 'ORDERS',
  DateTime? readAt,
}) => UserNotification(
  id: id,
  event: event,
  category: category,
  title: title,
  body: 'A notification body.',
  data: {'type': event, if (event != 'UNSUPPORTED') 'order_id': id},
  readAt: readAt,
  createdAt: DateTime.now().subtract(const Duration(minutes: 8)),
);

UserNotification withReadAt(UserNotification item, DateTime? readAt) =>
    UserNotification(
      id: item.id,
      event: item.event,
      category: item.category,
      title: item.title,
      body: item.body,
      data: item.data,
      readAt: readAt,
      createdAt: item.createdAt,
    );
