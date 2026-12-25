from django.urls import path

from .views import (
    BulkDeleteNotificationsView,
    DeleteAllNotificationsView,
    DeleteNotificationView,
    MarkAllNotificationsReadView,
    MarkNotificationReadView,
    RegisterDeviceView,
    UnreadNotificationCountView,
    UnregisterDeviceView,
    UserNotificationListView,
)

urlpatterns = [
    path("register-device/", RegisterDeviceView.as_view(), name="register-device"),
    path("unregister-device/", UnregisterDeviceView.as_view(), name="unregister-device"),
    path("unread-count/", UnreadNotificationCountView.as_view(), name="unread-count"),
    path("read-all/", MarkAllNotificationsReadView.as_view(), name="read-all"),
    path("bulk-delete/", BulkDeleteNotificationsView.as_view(), name="bulk-delete"),
    path("all/", DeleteAllNotificationsView.as_view(), name="delete-all"),
    path("<int:pk>/read/", MarkNotificationReadView.as_view(), name="mark-read"),
    path("<int:pk>/", DeleteNotificationView.as_view(), name="notification-detail"),
    path("", UserNotificationListView.as_view(), name="notification-list"),
]
