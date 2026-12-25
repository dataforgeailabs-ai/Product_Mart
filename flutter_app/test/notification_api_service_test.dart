import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_supply_flutter/services/authenticated_http_client.dart';
import 'package:hotel_supply_flutter/services/notification_api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> notificationJson({int id = 1, String? readAt}) => {
  'id': id,
  'event': 'ORDER_CONFIRMED',
  'category': 'ORDERS',
  'title': 'Order Confirmed',
  'body': 'Your order was confirmed.',
  'data': {'order_id': 23},
  'read_at': readAt,
  'created_at': '2026-12-25T10:00:00Z',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'test-access'});
  });

  AuthenticatedHttpClient authenticatedClient(
    Future<http.Response> Function(http.Request) handler,
  ) {
    return AuthenticatedHttpClient(
      storage: const FlutterSecureStorage(),
      innerClient: MockClient(handler),
    );
  }

  group('NotificationApiService', () {
    test('fetches paginated results with filters and existing auth', () async {
      http.Request? observedRequest;
      final client = authenticatedClient((request) async {
        observedRequest = request;
        return http.Response(
          jsonEncode({
            'count': 7,
            'next': 'https://example.test/api/notifications/?page=2',
            'previous': null,
            'results': [notificationJson()],
          }),
          200,
        );
      });
      final service = NotificationApiService(client: client);

      final page = await service.fetchNotifications(
        category: 'ORDERS',
        read: false,
        page: 1,
        pageSize: 20,
      );

      expect(observedRequest?.url.path, endsWith('/notifications/'));
      expect(observedRequest?.url.queryParameters, {
        'category': 'ORDERS',
        'read': 'false',
        'page': '1',
        'page_size': '20',
      });
      expect(observedRequest?.headers['authorization'], 'Bearer test-access');
      expect(page.totalCount, 7);
      expect(page.notifications.single.id, 1);
      expect(page.next, contains('page=2'));
      expect(page.previous, isNull);
      client.close();
    });

    test(
      'returns a valid empty page without hiding request failures',
      () async {
        final client = authenticatedClient((_) async {
          return http.Response(
            jsonEncode({
              'count': 0,
              'next': null,
              'previous': null,
              'results': [],
            }),
            200,
          );
        });
        final service = NotificationApiService(client: client);

        final page = await service.fetchNotifications();

        expect(page.notifications, isEmpty);
        expect(page.totalCount, 0);
        client.close();
      },
    );

    test('implements count, read, read-all and delete requests', () async {
      final requests = <http.Request>[];
      final client = authenticatedClient((request) async {
        requests.add(request);
        if (request.url.path.endsWith('/unread-count/')) {
          return http.Response('{"unread_count":2}', 200);
        }
        if (request.method == 'PATCH') {
          return http.Response(
            jsonEncode(notificationJson(readAt: '2026-12-25T10:15:00Z')),
            200,
          );
        }
        if (request.url.path.endsWith('/read-all/')) {
          return http.Response('{"updated_count":2}', 200);
        }
        return http.Response('{"deleted_count":3}', 200);
      });
      final service = NotificationApiService(client: client);

      expect(await service.fetchUnreadCount(), 2);
      final marked = await service.markAsRead(1);
      expect(marked.isRead, isTrue);
      expect(await service.markAllAsRead(), 2);
      expect(await service.deleteNotification(1), 3);
      expect(await service.bulkDeleteNotifications([1, 2, 3]), 3);
      expect(await service.deleteAllNotifications(), 3);

      expect(requests.map((request) => request.method), [
        'GET',
        'PATCH',
        'POST',
        'DELETE',
        'POST',
        'DELETE',
      ]);
      expect(jsonDecode(requests[4].body), {
        'ids': [1, 2, 3],
      });
      expect(
        requests.every(
          (request) => request.headers['authorization'] == 'Bearer test-access',
        ),
        isTrue,
      );
      client.close();
    });

    test('maps common HTTP errors to explicit API exceptions', () async {
      for (final statusCode in [401, 403, 404, 500]) {
        FlutterSecureStorage.setMockInitialValues({
          'access_token': 'test-access',
        });
        final client = authenticatedClient((_) async {
          return http.Response('{"detail":"server detail"}', statusCode);
        });
        final service = NotificationApiService(client: client);

        await expectLater(
          service.fetchUnreadCount(),
          throwsA(
            isA<NotificationApiException>()
                .having((error) => error.statusCode, 'statusCode', statusCode)
                .having((error) => error.message, 'message', 'server detail'),
          ),
        );
        client.close();
      }
    });

    test('rejects malformed successful response formats', () async {
      final client = authenticatedClient((_) async {
        return http.Response('{"unexpected":true}', 200);
      });
      final service = NotificationApiService(client: client);

      await expectLater(
        service.fetchNotifications(),
        throwsA(isA<NotificationApiException>()),
      );
      client.close();
    });

    test('reports network errors instead of returning empty results', () async {
      final client = authenticatedClient((_) async {
        throw http.ClientException('connection unavailable');
      });
      final service = NotificationApiService(client: client);

      await expectLater(
        service.fetchNotifications(),
        throwsA(
          isA<NotificationApiException>().having(
            (error) => error.message,
            'message',
            contains('Network unavailable'),
          ),
        ),
      );
      client.close();
    });
  });
}
