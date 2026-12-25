import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/user_notification.dart';
import '../../repositories/notification_repository.dart';
import '../../services/notification_service.dart';

class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({super.key, this.repository});

  final NotificationRepository? repository;

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  static const _pageSize = 20;
  static const _categories = <String?>[null, 'ORDERS', 'DELIVERY', 'PRODUCTS'];
  static const _readFilters = <String, bool?>{
    'All': null,
    'Unread': false,
    'Read': true,
  };

  late final NotificationRepository _repository;
  final ScrollController _scrollController = ScrollController();
  final List<UserNotification> _notifications = [];
  final Set<int> _selectedIds = {};
  final Set<int> _busyIds = {};

  String? _category;
  bool? _readFilter;
  int? _unreadCount;
  int _nextPage = 1;
  bool _hasMore = true;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _isMarkingAllRead = false;
  bool _isDeletingSelection = false;
  bool _selectionMode = false;
  String? _errorMessage;
  String? _loadMoreError;
  int _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? NotificationRepository();
    _scrollController.addListener(_handleScroll);
    unawaited(_loadFirstPage());
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 280) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadFirstPage() async {
    final generation = ++_requestGeneration;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isLoadingMore = false;
      _loadMoreError = null;
      _nextPage = 1;
      _hasMore = true;
      _selectedIds.clear();
    });

    try {
      final page = await _repository.fetchNotifications(
        category: _category,
        read: _readFilter,
        page: 1,
        pageSize: _pageSize,
      );
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _notifications
          ..clear()
          ..addAll(_uniqueNotifications(page.notifications));
        _nextPage = 2;
        _hasMore = page.next != null;
        _isLoading = false;
      });
      await _refreshUnreadCount(showError: true);
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      final message = _friendlyError(error);
      final hasVisibleNotifications = _notifications.isNotEmpty;
      setState(() {
        _errorMessage = hasVisibleNotifications ? null : message;
        _isLoading = false;
      });
      if (hasVisibleNotifications) _showMessage(message);
    }
  }

  Future<void> _loadMore() async {
    if (_isLoading || _isLoadingMore || !_hasMore || _errorMessage != null) {
      return;
    }
    setState(() {
      _isLoadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await _repository.fetchNotifications(
        category: _category,
        read: _readFilter,
        page: _nextPage,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      final existingIds = _notifications.map((item) => item.id).toSet();
      setState(() {
        _notifications.addAll(
          page.notifications.where((item) => existingIds.add(item.id)),
        );
        _nextPage++;
        _hasMore = page.next != null;
        _isLoadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingMore = false;
        _loadMoreError = _friendlyError(error);
      });
    }
  }

  List<UserNotification> _uniqueNotifications(List<UserNotification> items) {
    final ids = <int>{};
    return items.where((item) => ids.add(item.id)).toList();
  }

  Future<void> _refreshUnreadCount({bool showError = false}) async {
    try {
      final count = await _repository.fetchUnreadCount();
      if (!mounted) return;
      setState(() => _unreadCount = count);
    } catch (error) {
      if (!mounted) return;
      if (showError) _showMessage(_friendlyError(error));
    }
  }

  Future<void> _changeCategory(String? category) async {
    if (_category == category) return;
    setState(() => _category = category);
    await _loadFirstPage();
  }

  Future<void> _changeReadFilter(bool? read) async {
    if (_readFilter == read) return;
    setState(() => _readFilter = read);
    await _loadFirstPage();
  }

  Future<void> _openNotification(UserNotification notification) async {
    if (_selectionMode || _busyIds.contains(notification.id)) return;
    if (!notification.isRead) {
      setState(() => _busyIds.add(notification.id));
      try {
        final updated = await _repository.markAsRead(notification.id);
        if (!mounted) return;
        _replaceNotification(updated);
        await _refreshUnreadCount(showError: true);
      } catch (error) {
        if (mounted) _showMessage(_friendlyError(error));
        return;
      } finally {
        if (mounted) setState(() => _busyIds.remove(notification.id));
      }
    }

    final payload = <String, dynamic>{
      ...notification.data,
      'event': notification.data['event'] ?? notification.event,
    };
    final opened = await NotificationService.instance.openNotification(payload);
    if (!mounted) return;
    if (!opened) {
      _showMessage('This notification can’t be opened right now.');
      return;
    }
    await _refreshUnreadCount(showError: true);
  }

  void _replaceNotification(UserNotification updated) {
    final index = _notifications.indexWhere((item) => item.id == updated.id);
    if (index >= 0) {
      setState(() {
        if (_readFilter == false && updated.isRead) {
          _notifications.removeAt(index);
        } else {
          _notifications[index] = updated;
        }
      });
    }
  }

  Future<void> _deleteNotification(UserNotification notification) async {
    if (_busyIds.contains(notification.id)) return;
    setState(() => _busyIds.add(notification.id));
    try {
      await _repository.deleteNotification(notification.id);
      if (!mounted) return;
      setState(() {
        _notifications.removeWhere((item) => item.id == notification.id);
        _selectedIds.remove(notification.id);
      });
      await _refreshUnreadCount(showError: true);
      _showMessage('Notification deleted.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _busyIds.remove(notification.id));
    }
  }

  Future<void> _markAllAsRead() async {
    if (_isMarkingAllRead || (_unreadCount ?? 0) == 0) return;
    setState(() => _isMarkingAllRead = true);
    try {
      await _repository.markAllAsRead();
      if (!mounted) return;
      final now = DateTime.now();
      setState(() {
        if (_readFilter == false) {
          _notifications.clear();
          _hasMore = false;
        } else {
          for (var index = 0; index < _notifications.length; index++) {
            final item = _notifications[index];
            if (!item.isRead) {
              _notifications[index] = _withReadAt(item, now);
            }
          }
        }
        _unreadCount = 0;
      });
      await _refreshUnreadCount(showError: true);
      _showMessage('All notifications marked as read.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isMarkingAllRead = false);
    }
  }

  Future<void> _deleteSelected() async {
    if (_selectedIds.isEmpty || _isDeletingSelection) return;
    final ids = _selectedIds.toList(growable: false);
    setState(() => _isDeletingSelection = true);
    try {
      await _repository.bulkDeleteNotifications(ids);
      if (!mounted) return;
      setState(() {
        _notifications.removeWhere((item) => ids.contains(item.id));
        _selectedIds.clear();
        _selectionMode = false;
      });
      await _refreshUnreadCount(showError: true);
      _showMessage('Selected notifications deleted.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isDeletingSelection = false);
    }
  }

  UserNotification _withReadAt(UserNotification item, DateTime readAt) {
    return UserNotification(
      id: item.id,
      event: item.event,
      category: item.category,
      title: item.title,
      body: item.body,
      data: item.data,
      readAt: readAt,
      createdAt: item.createdAt,
    );
  }

  void _toggleSelected(int id) {
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _toggleSelectAllLoaded() {
    setState(() {
      final loadedIds = _notifications.map((item) => item.id).toSet();
      if (loadedIds.isNotEmpty && _selectedIds.containsAll(loadedIds)) {
        _selectedIds.removeAll(loadedIds);
      } else {
        _selectedIds.addAll(loadedIds);
      }
    });
  }

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) _selectedIds.clear();
    });
  }

  String _friendlyError(Object error) {
    final message = error.toString().replaceFirst('Exception: ', '');
    return message.isEmpty ? 'Unable to load notifications.' : message;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unreadLabel = _unreadCount == null
        ? 'Unread —'
        : 'Unread $_unreadCount';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Notifications'),
            Text(
              unreadLabel,
              style: theme.textTheme.labelSmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.88),
              ),
            ),
          ],
        ),
        actions: _selectionMode
            ? [
                IconButton(
                  tooltip: 'Delete selected notifications',
                  onPressed: _selectedIds.isEmpty || _isDeletingSelection
                      ? null
                      : _deleteSelected,
                  icon: _isDeletingSelection
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.delete_outline),
                ),
                IconButton(
                  tooltip: 'Exit selection mode',
                  onPressed: _toggleSelectionMode,
                  icon: const Icon(Icons.close),
                ),
              ]
            : [
                IconButton(
                  tooltip: 'Mark all as read',
                  onPressed: (_unreadCount ?? 0) == 0 || _isMarkingAllRead
                      ? null
                      : _markAllAsRead,
                  icon: _isMarkingAllRead
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.done_all),
                ),
                IconButton(
                  tooltip: 'Select notifications',
                  onPressed: _notifications.isEmpty
                      ? null
                      : _toggleSelectionMode,
                  icon: const Icon(Icons.checklist),
                ),
              ],
      ),
      body: Column(
        children: [
          _buildFilters(theme),
          if (_selectionMode && _notifications.isNotEmpty)
            _buildSelectionToolbar(theme),
          Expanded(child: _buildNotificationList(theme)),
        ],
      ),
    );
  }

  Widget _buildFilters(ThemeData theme) {
    const labels = {
      null: 'All',
      'ORDERS': 'Orders',
      'DELIVERY': 'Delivery',
      'PRODUCTS': 'Products',
    };

    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: _categories.map((category) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(labels[category]!),
                    selected: _category == category,
                    onSelected: (_) => _changeCategory(category),
                  ),
                );
              }).toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SegmentedButton<bool?>(
              segments: _readFilters.entries
                  .map(
                    (entry) => ButtonSegment<bool?>(
                      value: entry.value,
                      label: Text(entry.key),
                    ),
                  )
                  .toList(),
              selected: {_readFilter},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) _changeReadFilter(selection.first);
              },
              showSelectedIcon: false,
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionToolbar(ThemeData theme) {
    final allLoadedSelected =
        _notifications.isNotEmpty &&
        _selectedIds.containsAll(_notifications.map((item) => item.id));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: _toggleSelectAllLoaded,
            icon: Icon(
              allLoadedSelected ? Icons.deselect : Icons.select_all,
              size: 19,
            ),
            label: Text(
              allLoadedSelected ? 'Clear selection' : 'Select loaded',
            ),
          ),
          const Spacer(),
          Text(
            '${_selectedIds.length} selected',
            style: theme.textTheme.labelLarge,
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationList(ThemeData theme) {
    return RefreshIndicator(
      onRefresh: _loadFirstPage,
      child: CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_isLoading && _notifications.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_errorMessage != null && _notifications.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildErrorState(theme),
            )
          else if (_notifications.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(theme),
            )
          else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
              sliver: SliverList.builder(
                itemCount: _notifications.length,
                itemBuilder: (context, index) =>
                    _buildNotificationTile(theme, _notifications[index]),
              ),
            ),
            if (_isLoadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
            if (_loadMoreError != null)
              SliverToBoxAdapter(
                child: Center(
                  child: TextButton.icon(
                    onPressed: _loadMore,
                    icon: const Icon(Icons.refresh),
                    label: Text('Could not load more. ${_loadMoreError!}'),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? 'Unable to load notifications.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () => _loadFirstPage(),
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none,
              size: 50,
              color: theme.colorScheme.primary.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text('You’re all caught up', style: theme.textTheme.titleMedium),
            const SizedBox(height: 5),
            Text(
              'New notifications will appear here.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationTile(ThemeData theme, UserNotification item) {
    final color = _categoryColor(theme, item.category);
    final selected = _selectedIds.contains(item.id);
    final busy = _busyIds.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: item.isRead
            ? theme.colorScheme.surface
            : theme.colorScheme.primary.withValues(alpha: 0.055),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _selectionMode
              ? _toggleSelected(item.id)
              : _openNotification(item),
          child: Container(
            key: ValueKey('notification-tile-${item.id}'),
            padding: const EdgeInsets.fromLTRB(12, 13, 8, 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.65),
                width: selected ? 1.5 : 0.8,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_selectionMode)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 6),
                    child: Checkbox(
                      value: selected,
                      onChanged: (_) => _toggleSelected(item.id),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                else
                  Container(
                    width: 42,
                    height: 42,
                    margin: const EdgeInsets.only(right: 12, top: 2),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(_categoryIcon(item.category), color: color),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: item.isRead
                                    ? FontWeight.w500
                                    : FontWeight.w700,
                              ),
                            ),
                          ),
                          if (!item.isRead)
                            Container(
                              key: ValueKey('notification-unread-${item.id}'),
                              width: 8,
                              height: 8,
                              margin: const EdgeInsets.only(left: 8),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.body,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _relativeTime(item.createdAt),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!_selectionMode)
                  IconButton(
                    tooltip: 'Delete notification',
                    onPressed: busy ? null : () => _deleteNotification(item),
                    icon: busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_outline, size: 21),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _categoryIcon(String category) => switch (category) {
    'ORDERS' => Icons.shopping_bag_outlined,
    'DELIVERY' => Icons.local_shipping_outlined,
    'PRODUCTS' => Icons.inventory_2_outlined,
    _ => Icons.notifications_outlined,
  };

  Color _categoryColor(ThemeData theme, String category) => switch (category) {
    'ORDERS' => theme.colorScheme.primary,
    'DELIVERY' => const Color(0xFF4A6FA5),
    'PRODUCTS' => const Color(0xFF7A5BA7),
    _ => theme.colorScheme.secondary,
  };

  String _relativeTime(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime.toLocal());
    if (difference.isNegative || difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    if (difference.inDays == 1) return 'Yesterday';
    if (difference.inDays < 7) return '${difference.inDays}d ago';
    final date = dateTime.toLocal();
    return '${date.day}/${date.month}/${date.year}';
  }
}
