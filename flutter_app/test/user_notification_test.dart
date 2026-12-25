import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_supply_flutter/models/user_notification.dart';

void main() {
  group('UserNotification.fromJson', () {
    test('parses fields, timestamps, data and read state', () {
      final notification = UserNotification.fromJson({
        'id': 42,
        'event': 'ORDER_CONFIRMED',
        'category': 'ORDERS',
        'title': 'Order Confirmed',
        'body': 'Your order was confirmed.',
        'data': {'order_id': 9},
        'read_at': '2026-12-25T10:15:00Z',
        'created_at': '2026-12-24T08:00:00Z',
      });

      expect(notification.id, 42);
      expect(notification.event, 'ORDER_CONFIRMED');
      expect(notification.category, 'ORDERS');
      expect(notification.data, {'order_id': 9});
      expect(notification.readAt, DateTime.parse('2026-12-25T10:15:00Z'));
      expect(notification.createdAt, DateTime.parse('2026-12-24T08:00:00Z'));
      expect(notification.isRead, isTrue);
    });

    test('handles absent data and nullable read_at', () {
      final notification = UserNotification.fromJson({
        'id': '43',
        'event': 'ORDER_PACKED',
        'category': 'ORDERS',
        'title': 'Order Packed',
        'body': 'Your order is packed.',
        'created_at': '2026-12-24T08:00:00Z',
      });

      expect(notification.data, isEmpty);
      expect(notification.readAt, isNull);
      expect(notification.isRead, isFalse);
    });

    test('rejects malformed required values and timestamps', () {
      expect(
        () => UserNotification.fromJson({
          'id': 1,
          'event': 'ORDER_CONFIRMED',
          'category': 'ORDERS',
          'title': 'Title',
          'body': 'Body',
          'created_at': 'not-a-timestamp',
        }),
        throwsFormatException,
      );
    });
  });
}
