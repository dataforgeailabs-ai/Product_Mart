import 'dart:async';

import 'package:flutter/material.dart';

import '../repositories/notification_repository.dart';
import '../screens/notifications/notification_center_screen.dart';
import '../services/notification_service.dart';

class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key, this.repository, this.enabled = true});

  final NotificationRepository? repository;
  final bool enabled;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell>
    with WidgetsBindingObserver {
  late final NotificationRepository _repository;
  final NotificationService _notificationService = NotificationService.instance;

  int? _unreadCount;
  int _requestGeneration = 0;
  bool _isLoading = false;
  bool _hasError = false;
  bool _refreshAgain = false;
  bool _refreshAgainForced = false;
  Future<void>? _refreshTask;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? NotificationRepository();
    WidgetsBinding.instance.addObserver(this);
    _notificationService.foregroundNotificationVersion.addListener(
      _handleForegroundNotification,
    );
    _notificationService.authenticatedSessionVersion.addListener(
      _handleSessionChange,
    );
    if (_notificationService.authenticatedRole != null) {
      unawaited(_refreshUnreadCount());
    }
  }

  @override
  void didUpdateWidget(covariant NotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled && widget.enabled) {
      unawaited(_refreshUnreadCount());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshUnreadCount(force: true));
    }
  }

  void _handleForegroundNotification() {
    unawaited(_refreshUnreadCount(force: true));
  }

  void _handleSessionChange() {
    _requestGeneration++;
    final role = _notificationService.authenticatedRole;
    setState(() {
      _unreadCount = null;
      _hasError = false;
      _isLoading = false;
    });
    if (role == null) {
      _refreshAgain = false;
      return;
    }
    unawaited(_refreshUnreadCount(force: true));
  }

  Future<void> _refreshUnreadCount({bool force = false}) {
    if (!mounted || !widget.enabled) return Future<void>.value();
    if (_notificationService.authenticatedRole == null) {
      setState(() {
        _unreadCount = null;
        _isLoading = false;
        _hasError = false;
      });
      return Future<void>.value();
    }
    final currentTask = _refreshTask;
    if (currentTask != null) {
      _refreshAgain = true;
      _refreshAgainForced = _refreshAgainForced || force;
      return currentTask;
    }

    final task = _runRefreshLoop(force);
    _refreshTask = task;
    return task.whenComplete(() {
      if (identical(_refreshTask, task)) _refreshTask = null;
    });
  }

  Future<void> _runRefreshLoop(bool initialForce) async {
    var forceThisPass = initialForce;
    do {
      _refreshAgain = false;
      _refreshAgainForced = false;
      final role = _notificationService.authenticatedRole;
      if (!mounted || !widget.enabled || role == null) return;
      final generation = _requestGeneration;
      setState(() {
        _isLoading = true;
        _hasError = false;
      });
      try {
        final count = await _UnreadCountCoordinator.fetch(
          repository: _repository,
          sessionVersion:
              _notificationService.authenticatedSessionVersion.value,
          force: forceThisPass,
        );
        if (mounted &&
            generation == _requestGeneration &&
            _notificationService.authenticatedRole != null) {
          setState(() {
            _unreadCount = count;
            _hasError = false;
          });
        }
      } catch (_) {
        if (mounted && generation == _requestGeneration) {
          setState(() => _hasError = true);
        }
      } finally {
        if (mounted && generation == _requestGeneration) {
          setState(() => _isLoading = false);
        }
      }
      forceThisPass = _refreshAgainForced;
    } while (_refreshAgain && mounted && widget.enabled);
  }

  Future<void> _openNotificationCentre() async {
    if (!widget.enabled) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => NotificationCenterScreen(repository: _repository),
      ),
    );
    if (mounted) await _refreshUnreadCount(force: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationService.foregroundNotificationVersion.removeListener(
      _handleForegroundNotification,
    );
    _notificationService.authenticatedSessionVersion.removeListener(
      _handleSessionChange,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = _unreadCount;
    final tooltip = _hasError
        ? 'Notifications (unread count unavailable)'
        : 'Notifications${count == null ? '' : ': $count unread'}';

    return IconButton(
      tooltip: tooltip,
      onPressed: widget.enabled ? _openNotificationCentre : null,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          const Icon(Icons.notifications_outlined),
          if (count != null && count > 0)
            Positioned(
              right: -9,
              top: -7,
              child: Container(
                constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.error,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  count > 99 ? '99+' : '$count',
                  key: const ValueKey('notification-unread-badge'),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onError,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            )
          else if (_isLoading && count == null)
            const Positioned(
              right: -5,
              top: -5,
              child: SizedBox.square(
                dimension: 13,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_hasError)
            Positioned(
              right: -4,
              top: -4,
              child: Icon(
                Icons.error,
                size: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
        ],
      ),
    );
  }
}

class _UnreadCountCoordinator {
  static const _freshFor = Duration(seconds: 30);
  static int _sessionVersion = -1;
  static int? _cachedCount;
  static DateTime? _cachedAt;
  static Future<int>? _inFlight;
  static int? _inFlightSessionVersion;

  static Future<int> fetch({
    required NotificationRepository repository,
    required int sessionVersion,
    required bool force,
  }) {
    if (_sessionVersion != sessionVersion) {
      _sessionVersion = sessionVersion;
      _cachedCount = null;
      _cachedAt = null;
    }

    if (_inFlight != null && _inFlightSessionVersion == sessionVersion) {
      return _inFlight!;
    }
    final cachedAt = _cachedAt;
    if (!force &&
        _cachedCount != null &&
        cachedAt != null &&
        DateTime.now().difference(cachedAt) < _freshFor) {
      return Future<int>.value(_cachedCount);
    }

    final request = repository.fetchUnreadCount();
    _inFlight = request;
    _inFlightSessionVersion = sessionVersion;
    return request
        .then((count) {
          if (_sessionVersion == sessionVersion) {
            _cachedCount = count;
            _cachedAt = DateTime.now();
          }
          return count;
        })
        .whenComplete(() {
          if (identical(_inFlight, request)) {
            _inFlight = null;
            _inFlightSessionVersion = null;
          }
        });
  }
}
