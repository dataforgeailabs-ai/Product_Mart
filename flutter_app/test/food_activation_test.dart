import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_supply_flutter/models/food_item.dart';
import 'package:hotel_supply_flutter/screens/restaurant_food_management_screen.dart';
import 'package:hotel_supply_flutter/services/authenticated_http_client.dart';
import 'package:hotel_supply_flutter/services/food_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> foodJson({bool active = false}) => {
  'id': 4,
  'hotel': 7,
  'hotel_name': 'Test Hotel',
  'category': 2,
  'category_name': 'Rice',
  'name': 'Chicken fried rice',
  'description': '',
  'image': null,
  'price': '120.00',
  'food_type': 'NON_VEG',
  'preparation_time': 15,
  'serving_size': '',
  'spice_level': '',
  'ingredients': '',
  'allergens': '',
  'is_available': true,
  'is_active': active,
};

FoodItem foodItem({bool active = false}) =>
    FoodItem.fromJson(foodJson(active: active));

class _ManagementService extends FoodService {
  _ManagementService({
    this.failActivation = false,
    this.initiallyActive = false,
  });
  final bool failActivation;
  final bool initiallyActive;
  bool activationCalled = false;

  @override
  Future<List<FoodItem>> getFoodItems() async => [
    foodItem(active: initiallyActive),
  ];

  @override
  Future<FoodItem> setActive(int id, bool isActive) async {
    activationCalled = true;
    if (failActivation) throw Exception('Server rejected activation.');
    return foodItem(active: isActive);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('setActive PATCHes is_active to the item endpoint', () async {
    FlutterSecureStorage.setMockInitialValues({'access_token': 'test-token'});
    http.Request? observed;
    final client = AuthenticatedHttpClient(
      storage: const FlutterSecureStorage(),
      innerClient: MockClient((request) async {
        observed = request;
        return http.Response(jsonEncode(foodJson(active: true)), 200);
      }),
    );

    final updated = await FoodService(client: client).setActive(4, true);

    expect(observed?.method, 'PATCH');
    expect(observed?.url.path, endsWith('/food/items/4/'));
    expect(jsonDecode(observed!.body), {'is_active': true});
    expect(updated.isActive, isTrue);
    client.close();
  });

  testWidgets('inactive item menu activates and updates its active status', (
    tester,
  ) async {
    final service = _ManagementService();
    await tester.pumpWidget(
      MaterialApp(
        home: RestaurantFoodManagementScreen(hotelId: 7, service: service),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Active: No'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Activate'), findsOneWidget);
    expect(find.text('Deactivate'), findsNothing);
    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(service.activationCalled, isTrue);
    expect(find.text('Active: Yes'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('Food activated successfully.'), findsOneWidget);
  });

  testWidgets('activation failure keeps item inactive and shows an error', (
    tester,
  ) async {
    final service = _ManagementService(failActivation: true);
    await tester.pumpWidget(
      MaterialApp(
        home: RestaurantFoodManagementScreen(hotelId: 7, service: service),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activate'));
    await tester.pumpAndSettle();

    expect(find.text('Active: No'), findsOneWidget);
    expect(find.textContaining('Failed to activate food:'), findsOneWidget);
  });

  testWidgets('active item menu keeps edit and deactivate actions', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RestaurantFoodManagementScreen(
          hotelId: 7,
          service: _ManagementService(initiallyActive: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Deactivate'), findsOneWidget);
    expect(find.text('Activate'), findsNothing);
  });
}
