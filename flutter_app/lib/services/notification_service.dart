import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config/api_config.dart';
import '../screens/admin_orders_screen.dart';
import '../screens/admin_products_screen.dart';
import '../screens/delivery_orders_screen.dart';
import '../screens/my_orders_screen.dart';
import 'authenticated_http_client.dart';

/// Handles FCM initialization, device registration and notification display.

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();

  debugPrint('Background notification received: ${message.messageId}');
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'mistygo_general',
    'MistyGo Notifications',
    description: 'Notifications from MistyGo',
    importance: Importance.max,
  );

  bool _initialized = false;
  String? _registeredToken;
  Completer<String>? _registrationCompleter;
  GlobalKey<NavigatorState>? _navigatorKey;
  String? _authenticatedRole;
  Map<String, dynamic>? _pendingNotification;
  String? _pendingNotificationKey;
  bool _navigationScheduled = false;
  final Set<String> _handledNotificationKeys = <String>{};

  /// Signals foreground FCM arrivals to widgets that need a lightweight refresh.
  final ValueNotifier<int> foregroundNotificationVersion = ValueNotifier(0);

  /// Signals login, logout, and account changes without storing user data.
  final ValueNotifier<int> authenticatedSessionVersion = ValueNotifier(0);

  String? get authenticatedRole => _authenticatedRole;

  void setNavigatorKey(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
  }

  /// Set the verified role for the current in-memory authenticated session.
  void setAuthenticatedRole(String role) {
    _authenticatedRole = role;
    authenticatedSessionVersion.value++;
    _schedulePendingNavigation();
  }

  /// Clear the role and any queued notification navigation on logout.
  void clearAuthenticatedRole() {
    _authenticatedRole = null;
    _pendingNotification = null;
    _pendingNotificationKey = null;
    _handledNotificationKeys.clear();
    authenticatedSessionVersion.value++;
  }

  /// Called by MaterialApp after its navigator has been built.
  void onNavigatorReady() {
    _schedulePendingNavigation();
  }

  /// Initialize Firebase notification handling.
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      await Firebase.initializeApp();

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      await _localNotifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings(
            '@drawable/ic_stat_notification',
          ),
        ),
        onDidReceiveNotificationResponse: _handleLocalNotificationTap,
      );

      final launchDetails = await _localNotifications
          .getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse != null) {
        _handleLocalNotificationTap(launchDetails!.notificationResponse!);
      }

      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);

      await _messaging.requestPermission(alert: true, badge: true, sound: true);

      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

      FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

      final initialMessage = await _messaging.getInitialMessage();

      if (initialMessage != null) {
        _handleNotificationTap(initialMessage);
      }

      // Register this Firebase installation whenever registration is updated.
      _messaging.onRegistered.listen((token) async {
        _registeredToken = token;
        final completer = _registrationCompleter;
        if (completer != null && !completer.isCompleted) {
          completer.complete(token);
        }
        final accessToken = await secureStorage.read(key: 'access_token');

        if (accessToken != null && accessToken.isNotEmpty) {
          await _registerToken(token);
        }
      });

      _initialized = true;

      debugPrint('MistyGo notification service initialized.');
    } catch (e) {
      debugPrint('Notification initialization failed: $e');
    }
  }

  /// Register the current FCM token with Django after successful login.
  Future<void> registerDevice() async {
    try {
      final existingToken = _registeredToken;
      if (existingToken != null && existingToken.isNotEmpty) {
        await _registerToken(existingToken);
        return;
      }

      final completer = Completer<String>();
      _registrationCompleter = completer;
      await _messaging.register();
      final token = await completer.future.timeout(const Duration(seconds: 10));
      await _registerToken(token);
    } catch (e) {
      debugPrint('FCM device registration failed: $e');
    } finally {
      _registrationCompleter = null;
    }
  }

  Future<void> _registerToken(String token) async {
    try {
      final response = await AuthenticatedHttpClient.instance.post(
        Uri.parse(ApiConfig.registerDevice),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'token': token,
          'platform': 'ANDROID',
          'device_name': 'MistyGo Android App',
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        debugPrint('FCM device registered successfully.');
      } else {
        debugPrint(
          'FCM registration failed: '
          '${response.statusCode} ${response.body}',
        );
      }
    } catch (e) {
      debugPrint('FCM registration error: $e');
    }
  }

  /// Unregister this device before logging out.
  Future<void> unregisterDevice() async {
    try {
      final token = _registeredToken;
      if (token == null || token.isEmpty) return;

      final response = await AuthenticatedHttpClient.instance.post(
        Uri.parse(ApiConfig.unregisterDevice),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'token': token}),
      );

      debugPrint('FCM unregister response: ${response.statusCode}');
    } catch (e) {
      debugPrint('FCM device unregistration failed: $e');
    }
  }

  /// Display notifications while the app is in the foreground.
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    foregroundNotificationVersion.value++;
    final notification = message.notification;

    if (notification == null) return;

    await _localNotifications.show(
      id: message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch,
      title: notification.title ?? 'MistyGo',
      body: notification.body ?? '',
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@drawable/ic_stat_notification',
        ),
      ),
      payload: jsonEncode(message.data),
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    debugPrint('Notification opened: ${message.data}');
    _queueNotification(Map<String, dynamic>.from(message.data));
  }

  void _handleLocalNotificationTap(NotificationResponse response) {
    debugPrint('Local notification opened: ${response.payload}');

    if (response.payload == null) return;

    try {
      final decoded = jsonDecode(response.payload!);
      if (decoded is! Map) {
        debugPrint('Ignoring notification payload that is not an object.');
        return;
      }
      final data = <String, dynamic>{
        for (final entry in decoded.entries)
          if (entry.key is String) entry.key as String: entry.value,
      };
      _queueNotification(data);
    } catch (e) {
      debugPrint('Unable to decode notification payload: $e');
    }
  }

  void _queueNotification(Map<String, dynamic> data) {
    final type = data['type'];
    if (type is! String || type.isEmpty) return;

    final key = _notificationKey(data);
    if (_handledNotificationKeys.contains(key) ||
        _pendingNotificationKey == key) {
      return;
    }

    _pendingNotification = data;
    _pendingNotificationKey = key;
    _schedulePendingNavigation();
  }

  String _notificationKey(Map<String, dynamic> data) {
    final sortedKeys = data.keys.toList()..sort();
    return jsonEncode({for (final key in sortedKeys) key: data[key]});
  }

  void _schedulePendingNavigation() {
    if (_navigationScheduled ||
        _pendingNotification == null ||
        _authenticatedRole == null ||
        _navigatorKey?.currentState == null) {
      return;
    }

    _navigationScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigationScheduled = false;
      _navigatePendingNotification();
    });
  }

  /// Opens the role-appropriate destination for a persisted notification.
  /// Returns false when the session, payload, role, or navigator is not ready.
  Future<bool> openNotification(Map<String, dynamic> data) async {
    final navigator = _navigatorKey?.currentState;
    final role = _authenticatedRole;
    if (navigator == null || role == null) return false;

    final key = _notificationKey(data);
    if (_handledNotificationKeys.contains(key)) return false;

    final destination = _destinationForNotification(data, role);
    if (destination == null) return false;

    _rememberHandledNotification(key);
    await navigator.push<void>(
      MaterialPageRoute<void>(builder: (_) => destination),
    );
    return true;
  }

  Widget? _destinationForNotification(Map<String, dynamic> data, String role) {
    final rawType = data['type'] ?? data['event'];
    if (rawType is! String || rawType.trim().isEmpty) return null;
    final type = rawType.trim().toUpperCase();

    bool hasIdentifier(String key) {
      final value = data[key];
      if (value is int) return value > 0;
      if (value is String) {
        final parsed = int.tryParse(value);
        return parsed != null && parsed > 0;
      }
      return false;
    }

    switch (type) {
      case 'PRODUCT_CREATED'
          when (role == 'ADMIN' || role == 'SUPERADMIN') &&
              hasIdentifier('product_id'):
        return const AdminProductsScreen();
      case 'PRODUCT_ORDER_CREATED'
          when (role == 'ADMIN' || role == 'SUPERADMIN') &&
              hasIdentifier('order_id'):
        return const AdminOrdersScreen();
      case 'ORDER_CONFIRMED' ||
              'ORDER_PACKED' ||
              'ORDER_OUT_FOR_DELIVERY' ||
              'ORDER_DELIVERED'
          when role == 'HOTEL' && hasIdentifier('order_id'):
        return const MyOrdersScreen();
      case 'DELIVERY_ASSIGNED'
          when role == 'DELIVERY' && hasIdentifier('checkout_id'):
        return const DeliveryOrdersScreen();
      case 'DELIVERY_PERSON_ASSIGNED'
          when role == 'HOTEL' && hasIdentifier('checkout_id'):
        return const MyOrdersScreen();
      default:
        return null;
    }
  }

  void _navigatePendingNotification() {
    final data = _pendingNotification;
    final key = _pendingNotificationKey;
    if (data == null ||
        key == null ||
        _navigatorKey?.currentState == null ||
        _authenticatedRole == null) {
      return;
    }
    _pendingNotification = null;
    _pendingNotificationKey = null;
    unawaited(openNotification(data));
  }

  void _rememberHandledNotification(String key) {
    _handledNotificationKeys.add(key);
    if (_handledNotificationKeys.length > 64) {
      _handledNotificationKeys.remove(_handledNotificationKeys.first);
    }
  }
}
