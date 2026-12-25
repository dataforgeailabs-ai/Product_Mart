from datetime import timedelta
from unittest.mock import call, patch

from django.contrib.auth import get_user_model
from django.db import IntegrityError, transaction
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from .models import DeviceToken, UserNotification
from .order_events import (
    schedule_customer_notification,
    schedule_delivery_notification,
    schedule_notification,
)


User = get_user_model()


class OrderEventNotificationTests(TestCase):
    def create_user(self, username, is_active=True, role=None):
        values = {
            "username": username,
            "email": f"{username}@example.test",
            "password": "test-password",
            "is_active": is_active,
        }
        if role is not None:
            values["role"] = role
        return User.objects.create_user(**values)

    @patch("notifications.order_events.send_to_user")
    def test_customer_notification_runs_after_commit_with_string_payload(self, send):
        user = self.create_user("customer-recipient")

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            notification, created = schedule_customer_notification(
                event="ORDER_CONFIRMED",
                user_id=user.pk,
                title="Order Confirmed",
                body="Your order ORD-1 has been confirmed.",
                data={"type": "ORDER_CONFIRMED", "order_id": 17},
                category=UserNotification.Category.ORDERS,
                business_key="order:17",
            )

            self.assertTrue(created)
            self.assertEqual(notification.recipient, user)
            self.assertEqual(notification.event, "ORDER_CONFIRMED")
            self.assertEqual(notification.category, UserNotification.Category.ORDERS)
            self.assertEqual(notification.data["order_id"], 17)
            self.assertIsNone(notification.read_at)
            send.assert_not_called()

        self.assertEqual(len(callbacks), 1)
        send.assert_not_called()
        for callback in callbacks:
            callback()
        notification.refresh_from_db()
        send.assert_called_once_with(
            user,
            "Order Confirmed",
            "Your order ORD-1 has been confirmed.",
            {
                "type": "ORDER_CONFIRMED",
                "order_id": "17",
                "notification_id": str(notification.pk),
            },
        )

    @patch("notifications.order_events.send_to_user")
    def test_delivery_notification_runs_after_commit_with_string_payload(self, send):
        user = self.create_user("delivery-recipient")

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            notification, created = schedule_delivery_notification(
                event="DELIVERY_ASSIGNED",
                delivery_user_id=user.pk,
                title="New Delivery Assigned",
                body="Checkout: CHK-1.",
                data={"type": "DELIVERY_ASSIGNED", "checkout_id": 23},
                business_key="checkout:23:assignment:occurrence-1",
            )
            self.assertTrue(created)
            self.assertEqual(notification.recipient, user)
            self.assertEqual(notification.category, UserNotification.Category.DELIVERY)
            send.assert_not_called()

        self.assertEqual(len(callbacks), 1)
        send.assert_not_called()
        for callback in callbacks:
            callback()
        notification.refresh_from_db()
        send.assert_called_once_with(
            user,
            "New Delivery Assigned",
            "Checkout: CHK-1.",
            {
                "type": "DELIVERY_ASSIGNED",
                "checkout_id": "23",
                "notification_id": str(notification.pk),
            },
        )

    @patch("notifications.order_events.send_to_user")
    def test_customer_notification_skips_inactive_and_deleted_users(self, send):
        inactive_user = self.create_user("inactive-customer", is_active=False)
        deleted_user = self.create_user("deleted-customer")
        deleted_user_id = deleted_user.pk

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            schedule_customer_notification(
                "ORDER_CONFIRMED",
                inactive_user.pk,
                "Title",
                "Body",
                category=UserNotification.Category.ORDERS,
                business_key="order:inactive",
            )
            schedule_customer_notification(
                "ORDER_CONFIRMED",
                deleted_user_id,
                "Title",
                "Body",
                category=UserNotification.Category.ORDERS,
                business_key="order:deleted",
            )
            deleted_user.delete()

        send.assert_not_called()
        for callback in callbacks:
            callback()
        send.assert_not_called()

    @patch("notifications.order_events.send_to_user")
    def test_delivery_notification_skips_inactive_and_deleted_users(self, send):
        inactive_user = self.create_user("inactive-delivery", is_active=False)
        deleted_user = self.create_user("deleted-delivery")
        deleted_user_id = deleted_user.pk

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            schedule_delivery_notification(
                "DELIVERY_ASSIGNED",
                inactive_user.pk,
                "Title",
                "Body",
                business_key="checkout:inactive:assignment:1",
            )
            schedule_delivery_notification(
                "DELIVERY_ASSIGNED",
                deleted_user_id,
                "Title",
                "Body",
                business_key="checkout:deleted:assignment:1",
            )
            deleted_user.delete()

        send.assert_not_called()
        for callback in callbacks:
            callback()
        send.assert_not_called()

    @patch(
        "notifications.order_events.send_to_user",
        side_effect=RuntimeError("dispatch failed"),
    )
    def test_customer_dispatch_exception_is_logged_and_swallowed(self, send):
        user = self.create_user("customer-error")

        with self.assertLogs("notifications.order_events", level="WARNING") as logs:
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                schedule_customer_notification(
                    "ORDER_CONFIRMED",
                    user.pk,
                    "Title",
                    "Body",
                    category=UserNotification.Category.ORDERS,
                    business_key="order:error",
                )
                send.assert_not_called()
            send.assert_not_called()
            for callback in callbacks:
                callback()

        self.assertTrue(any("ORDER_CONFIRMED" in entry for entry in logs.output))
        self.assertTrue(any("RuntimeError" in entry for entry in logs.output))
        send.assert_called_once()
        self.assertEqual(UserNotification.objects.count(), 1)

    @patch(
        "notifications.order_events.send_to_user",
        side_effect=RuntimeError("dispatch failed"),
    )
    def test_delivery_dispatch_exception_is_logged_and_swallowed(self, send):
        user = self.create_user("delivery-error")

        with self.assertLogs("notifications.order_events", level="WARNING") as logs:
            with self.captureOnCommitCallbacks(execute=False) as callbacks:
                schedule_delivery_notification(
                    "DELIVERY_ASSIGNED",
                    user.pk,
                    "Title",
                    "Body",
                    business_key="checkout:error:assignment:1",
                )
                send.assert_not_called()
            send.assert_not_called()
            for callback in callbacks:
                callback()

        self.assertTrue(any("DELIVERY_ASSIGNED" in entry for entry in logs.output))
        self.assertTrue(any("RuntimeError" in entry for entry in logs.output))
        send.assert_called_once()
        self.assertEqual(UserNotification.objects.count(), 1)

    @patch("notifications.order_events.send_to_user")
    def test_admin_notification_normalizes_event_and_targets_active_admin_roles(
        self, send
    ):
        admin = self.create_user("admin-event", role=User.Role.ADMIN)
        superadmin = self.create_user("superadmin-event", role=User.Role.SUPERADMIN)
        self.create_user("hotel-event", role=User.Role.HOTEL)
        self.create_user(
            "inactive-admin-event", role=User.Role.ADMIN, is_active=False
        )

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            notifications = schedule_notification(
                event="product_order_created",
                title="New Product Order",
                body="A new product order is awaiting review.",
                data={"event": "product_order_created", "order_id": 41},
                include_admins=True,
                category=UserNotification.Category.ORDERS,
                business_key="order:41",
            )
            send.assert_not_called()

        self.assertEqual(len(notifications), 2)
        self.assertEqual(len(callbacks), 2)
        self.assertEqual(
            set(UserNotification.objects.values_list("recipient_id", flat=True)),
            {admin.pk, superadmin.pk},
        )
        for notification in notifications:
            self.assertEqual(notification.event, "PRODUCT_ORDER_CREATED")
            self.assertEqual(notification.category, UserNotification.Category.ORDERS)
            self.assertEqual(notification.title, "New Product Order")
            self.assertEqual(notification.body, "A new product order is awaiting review.")

        for callback in callbacks:
            callback()

        self.assertEqual(
            {entry.args[0] for entry in send.call_args_list},
            {admin, superadmin},
        )
        for entry in send.call_args_list:
            self.assertEqual(entry.args[3]["order_id"], "41")
            self.assertIn("notification_id", entry.args[3])

    @patch("notifications.order_events.send_to_user")
    def test_duplicate_event_creates_one_record_and_one_push(self, send):
        user = self.create_user("duplicate-event")
        arguments = {
            "event": "ORDER_CONFIRMED",
            "user_id": user.pk,
            "title": "Order Confirmed",
            "body": "Your order was confirmed.",
            "data": {"order_id": 99},
            "category": UserNotification.Category.ORDERS,
            "business_key": "order:99",
        }

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            first, first_created = schedule_customer_notification(**arguments)
            second, second_created = schedule_customer_notification(**arguments)

        self.assertTrue(first_created)
        self.assertFalse(second_created)
        self.assertEqual(first.pk, second.pk)
        self.assertEqual(UserNotification.objects.count(), 1)
        self.assertEqual(len(callbacks), 1)
        send.assert_not_called()
        callbacks[0]()
        send.assert_called_once()

    @patch("notifications.order_events.send_to_user")
    def test_transaction_rollback_removes_history_and_suppresses_push(self, send):
        user = self.create_user("rollback-event")

        with self.captureOnCommitCallbacks(execute=True) as callbacks:
            try:
                with transaction.atomic():
                    schedule_customer_notification(
                        event="ORDER_CONFIRMED",
                        user_id=user.pk,
                        title="Order Confirmed",
                        body="Your order was confirmed.",
                        category=UserNotification.Category.ORDERS,
                        business_key="order:rollback",
                    )
                    self.assertEqual(UserNotification.objects.count(), 1)
                    raise RuntimeError("roll back notification history")
            except RuntimeError as exc:
                self.assertEqual(str(exc), "roll back notification history")

        self.assertEqual(callbacks, [])
        self.assertEqual(UserNotification.objects.count(), 0)
        send.assert_not_called()

    @patch("notifications.order_events.send_to_user")
    def test_delivery_reassignment_occurrences_create_distinct_history(self, send):
        delivery_user = self.create_user("reassigned-delivery", role=User.Role.DELIVERY)

        with self.captureOnCommitCallbacks(execute=False) as callbacks:
            first, first_created = schedule_delivery_notification(
                "DELIVERY_ASSIGNED",
                delivery_user.pk,
                "New Delivery Assigned",
                "Checkout CHK-10.",
                {"checkout_id": 10},
                business_key="checkout:10:assignment:timestamp-1",
            )
            second, second_created = schedule_delivery_notification(
                "DELIVERY_ASSIGNED",
                delivery_user.pk,
                "New Delivery Assigned",
                "Checkout CHK-10.",
                {"checkout_id": 10},
                business_key="checkout:10:assignment:timestamp-2",
            )

        self.assertTrue(first_created)
        self.assertTrue(second_created)
        self.assertNotEqual(first.pk, second.pk)
        self.assertEqual(UserNotification.objects.count(), 2)
        self.assertEqual(len(callbacks), 2)
        for callback in callbacks:
            callback()
        self.assertEqual(send.call_count, 2)

    def test_history_persistence_failure_is_logged_and_propagated(self):
        user = self.create_user("persistence-error")
        manager = UserNotification.objects

        with patch.object(
            manager,
            "get_or_create",
            side_effect=RuntimeError("notification storage unavailable"),
        ):
            with self.assertLogs("notifications.order_events", level="ERROR"):
                with self.assertRaisesRegex(
                    RuntimeError, "notification storage unavailable"
                ):
                    schedule_customer_notification(
                        event="ORDER_CONFIRMED",
                        user_id=user.pk,
                        title="Order Confirmed",
                        body="Your order was confirmed.",
                        category=UserNotification.Category.ORDERS,
                        business_key="order:persistence-error",
                    )


class UserNotificationModelTests(TestCase):
    def setUp(self):
        self.recipient = User.objects.create_user(
            username="notification-model-recipient",
            email="notification-model-recipient@example.test",
            password="test-password",
        )

    def create_notification(self, **overrides):
        values = {
            "recipient": self.recipient,
            "event": "ORDER_CONFIRMED",
            "category": UserNotification.Category.ORDERS,
            "title": "Order Confirmed",
            "body": "Your order has been confirmed.",
            "dedupe_key": "ORDER_CONFIRMED:order-101:user-1",
        }
        values.update(overrides)
        return UserNotification.objects.create(**values)

    def test_notification_can_be_created_with_valid_data(self):
        notification = self.create_notification(
            data={"order_id": "101", "type": "ORDER_CONFIRMED"}
        )

        self.assertIsNotNone(notification.pk)
        self.assertEqual(notification.event, "ORDER_CONFIRMED")
        self.assertEqual(notification.category, UserNotification.Category.ORDERS)
        self.assertEqual(notification.title, "Order Confirmed")
        self.assertEqual(notification.body, "Your order has been confirmed.")
        self.assertEqual(
            notification.data,
            {"order_id": "101", "type": "ORDER_CONFIRMED"},
        )

    def test_notification_is_related_to_its_recipient(self):
        notification = self.create_notification()

        self.assertEqual(notification.recipient, self.recipient)
        self.assertIn(notification, self.recipient.notifications.all())

    def test_data_defaults_to_an_empty_dictionary(self):
        notification = self.create_notification()

        self.assertEqual(notification.data, {})

    def test_new_notification_is_unread(self):
        notification = self.create_notification()

        self.assertIsNone(notification.read_at)

    def test_read_notification_has_a_read_timestamp(self):
        read_at = timezone.now()
        notification = self.create_notification(read_at=read_at)

        self.assertEqual(notification.read_at, read_at)

    def test_duplicate_dedupe_key_is_rejected(self):
        self.create_notification()

        with self.assertRaises(IntegrityError):
            with transaction.atomic():
                self.create_notification()

    def test_notifications_are_ordered_newest_first(self):
        older = self.create_notification(
            dedupe_key="ORDER_CONFIRMED:order-100:user-1"
        )
        newer = self.create_notification(
            dedupe_key="ORDER_CONFIRMED:order-101:user-1"
        )
        UserNotification.objects.filter(pk=older.pk).update(
            created_at=timezone.now() - timedelta(days=1)
        )

        self.assertEqual(
            list(UserNotification.objects.values_list("pk", flat=True)),
            [newer.pk, older.pk],
        )

    def test_category_choices_are_defined(self):
        self.assertEqual(
            UserNotification.Category.values,
            ["ORDERS", "DELIVERY", "PRODUCTS"],
        )
        self.assertEqual(
            {
                value
                for value, _label in UserNotification._meta.get_field(
                    "category"
                ).choices
            },
            {"ORDERS", "DELIVERY", "PRODUCTS"},
        )


class NotificationCentreApiTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="notification-api-owner",
            email="notification-api-owner@example.test",
            password="test-password",
        )
        self.other_user = User.objects.create_user(
            username="notification-api-other",
            email="notification-api-other@example.test",
            password="test-password",
        )
        self.client = APIClient()
        self.client.force_authenticate(self.user)

    def create_notification(
        self,
        recipient=None,
        *,
        category=UserNotification.Category.ORDERS,
        read_at=None,
        key="1",
        created_at=None,
    ):
        notification = UserNotification.objects.create(
            recipient=recipient or self.user,
            event="ORDER_CONFIRMED",
            category=category,
            title="Order Confirmed",
            body=f"Notification {key}",
            data={"order_id": key},
            read_at=read_at,
            dedupe_key=f"api:{recipient.pk if recipient else self.user.pk}:{key}",
        )
        if created_at is not None:
            UserNotification.objects.filter(pk=notification.pk).update(
                created_at=created_at
            )
            notification.refresh_from_db()
        return notification

    def test_all_notification_endpoints_require_authentication(self):
        client = APIClient()
        requests = [
            client.get("/api/notifications/"),
            client.get("/api/notifications/unread-count/"),
            client.patch("/api/notifications/1/read/", {}, format="json"),
            client.post("/api/notifications/read-all/", {}, format="json"),
            client.delete("/api/notifications/1/"),
            client.post(
                "/api/notifications/bulk-delete/", {"ids": [1]}, format="json"
            ),
            client.delete("/api/notifications/all/"),
            client.post(
                "/api/notifications/register-device/",
                {"token": "unauth-token"},
                format="json",
            ),
            client.post(
                "/api/notifications/unregister-device/",
                {"token": "unauth-token"},
                format="json",
            ),
        ]

        self.assertTrue(all(response.status_code == 401 for response in requests))

    def test_list_returns_only_owned_notifications_newest_first(self):
        old_time = timezone.now() - timedelta(days=2)
        new_time = timezone.now() - timedelta(days=1)
        older = self.create_notification(key="owned-old", created_at=old_time)
        newer = self.create_notification(key="owned-new", created_at=new_time)
        self.create_notification(
            self.other_user, key="other-user", created_at=timezone.now()
        )

        response = self.client.get("/api/notifications/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["count"], 2)
        self.assertEqual(
            [item["id"] for item in response.data["results"]],
            [newer.pk, older.pk],
        )
        self.assertEqual(
            set(response.data["results"][0]),
            {"id", "event", "category", "title", "body", "data", "read_at", "created_at"},
        )

    def test_list_pagination_honors_page_and_page_size(self):
        notifications = [
            self.create_notification(key=f"page-{index}") for index in range(3)
        ]

        first_page = self.client.get(
            "/api/notifications/?page=1&page_size=2"
        )
        second_page = self.client.get(
            "/api/notifications/?page=2&page_size=2"
        )

        self.assertEqual(first_page.status_code, 200)
        self.assertEqual(first_page.data["count"], 3)
        self.assertEqual(len(first_page.data["results"]), 2)
        self.assertIsNotNone(first_page.data["next"])
        self.assertEqual(len(second_page.data["results"]), 1)
        self.assertIsNotNone(first_page.data["results"][0]["created_at"])
        self.assertEqual(len(notifications), 3)

    def test_category_filter_returns_matching_category(self):
        order_notification = self.create_notification(
            category=UserNotification.Category.ORDERS,
            key="category-order",
        )
        self.create_notification(
            category=UserNotification.Category.DELIVERY,
            key="category-delivery",
        )

        response = self.client.get("/api/notifications/?category=ORDERS")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            [item["id"] for item in response.data["results"]],
            [order_notification.pk],
        )

    def test_read_filter_returns_read_or_unread_records(self):
        unread = self.create_notification(key="filter-unread")
        read = self.create_notification(
            read_at=timezone.now(), key="filter-read"
        )

        unread_response = self.client.get("/api/notifications/?read=false")
        read_response = self.client.get("/api/notifications/?read=true")

        self.assertEqual(
            [item["id"] for item in unread_response.data["results"]],
            [unread.pk],
        )
        self.assertEqual(
            [item["id"] for item in read_response.data["results"]],
            [read.pk],
        )

    def test_invalid_category_and_read_filter_are_rejected(self):
        category_response = self.client.get("/api/notifications/?category=OTHER")
        read_response = self.client.get("/api/notifications/?read=sometimes")

        self.assertEqual(category_response.status_code, 400)
        self.assertEqual(read_response.status_code, 400)

    def test_unread_count_is_scoped_to_user_and_null_read_at(self):
        self.create_notification(key="count-unread-1")
        self.create_notification(key="count-unread-2")
        self.create_notification(read_at=timezone.now(), key="count-read")
        self.create_notification(self.other_user, key="other-unread")

        response = self.client.get("/api/notifications/unread-count/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {"unread_count": 2})

    def test_user_can_mark_owned_notification_as_read(self):
        notification = self.create_notification(key="mark-read")

        response = self.client.patch(
            f"/api/notifications/{notification.pk}/read/", {}, format="json"
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["id"], notification.pk)
        self.assertIsNotNone(response.data["read_at"])
        notification.refresh_from_db()
        self.assertIsNotNone(notification.read_at)

    def test_user_cannot_mark_another_users_notification_as_read(self):
        notification = self.create_notification(
            self.other_user, key="other-mark-read"
        )

        response = self.client.patch(
            f"/api/notifications/{notification.pk}/read/", {}, format="json"
        )

        self.assertEqual(response.status_code, 404)
        notification.refresh_from_db()
        self.assertIsNone(notification.read_at)

    def test_marking_read_again_preserves_original_timestamp(self):
        original_read_at = timezone.now() - timedelta(hours=1)
        notification = self.create_notification(
            read_at=original_read_at, key="already-read"
        )

        response = self.client.patch(
            f"/api/notifications/{notification.pk}/read/", {}, format="json"
        )

        self.assertEqual(response.status_code, 200)
        notification.refresh_from_db()
        self.assertEqual(notification.read_at, original_read_at)

    def test_mark_all_read_updates_only_owned_unread_records(self):
        first = self.create_notification(key="read-all-first")
        second = self.create_notification(key="read-all-second")
        old_read_at = timezone.now() - timedelta(days=1)
        already_read = self.create_notification(
            read_at=old_read_at, key="read-all-preserve"
        )
        other = self.create_notification(self.other_user, key="read-all-other")

        response = self.client.post(
            "/api/notifications/read-all/", {}, format="json"
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {"updated_count": 2})
        first.refresh_from_db()
        second.refresh_from_db()
        already_read.refresh_from_db()
        other.refresh_from_db()
        self.assertIsNotNone(first.read_at)
        self.assertIsNotNone(second.read_at)
        self.assertEqual(already_read.read_at, old_read_at)
        self.assertIsNone(other.read_at)

    def test_user_can_delete_owned_notification(self):
        notification = self.create_notification(key="delete-owned")

        response = self.client.delete(f"/api/notifications/{notification.pk}/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {"deleted_count": 1})
        self.assertFalse(UserNotification.objects.filter(pk=notification.pk).exists())

    def test_user_cannot_delete_another_users_notification(self):
        notification = self.create_notification(
            self.other_user, key="delete-other"
        )

        response = self.client.delete(f"/api/notifications/{notification.pk}/")

        self.assertEqual(response.status_code, 404)
        self.assertTrue(UserNotification.objects.filter(pk=notification.pk).exists())

    def test_bulk_delete_only_removes_owned_existing_ids(self):
        first = self.create_notification(key="bulk-first")
        second = self.create_notification(key="bulk-second")
        other = self.create_notification(self.other_user, key="bulk-other")

        response = self.client.post(
            "/api/notifications/bulk-delete/",
            {"ids": [first.pk, second.pk, other.pk, 999999]},
            format="json",
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {"deleted_count": 2})
        self.assertFalse(UserNotification.objects.filter(pk=first.pk).exists())
        self.assertFalse(UserNotification.objects.filter(pk=second.pk).exists())
        self.assertTrue(UserNotification.objects.filter(pk=other.pk).exists())

    def test_bulk_delete_rejects_invalid_or_empty_ids(self):
        payloads = [
            {},
            {"ids": []},
            {"ids": "1"},
            {"ids": ["1"]},
            {"ids": [True]},
            {"ids": [0]},
            {"ids": [-1]},
        ]

        for payload in payloads:
            with self.subTest(payload=payload):
                response = self.client.post(
                    "/api/notifications/bulk-delete/",
                    payload,
                    format="json",
                )
                self.assertEqual(response.status_code, 400)

    def test_delete_all_is_owned_and_does_not_delete_device_tokens(self):
        self.create_notification(key="delete-all-first")
        self.create_notification(key="delete-all-second")
        other = self.create_notification(self.other_user, key="delete-all-other")
        own_token = DeviceToken.objects.create(
            user=self.user, token="notification-api-owner-token"
        )
        other_token = DeviceToken.objects.create(
            user=self.other_user, token="notification-api-other-token"
        )

        response = self.client.delete("/api/notifications/all/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, {"deleted_count": 2})
        self.assertFalse(
            UserNotification.objects.filter(recipient=self.user).exists()
        )
        self.assertTrue(UserNotification.objects.filter(pk=other.pk).exists())
        self.assertTrue(DeviceToken.objects.filter(pk=own_token.pk).exists())
        self.assertTrue(DeviceToken.objects.filter(pk=other_token.pk).exists())

    def test_existing_device_register_and_unregister_endpoints_still_work(self):
        register_response = self.client.post(
            "/api/notifications/register-device/",
            {
                "token": "notification-centre-device-token",
                "platform": DeviceToken.Platform.ANDROID,
                "device_name": "Test device",
            },
            format="json",
        )

        self.assertEqual(register_response.status_code, 201)
        device = DeviceToken.objects.get(
            token_hash=DeviceToken.hash_token("notification-centre-device-token")
        )
        self.assertEqual(device.user, self.user)

        unregister_response = self.client.post(
            "/api/notifications/unregister-device/",
            {"token": "notification-centre-device-token"},
            format="json",
        )

        self.assertEqual(unregister_response.status_code, 200)
        self.assertFalse(DeviceToken.objects.filter(pk=device.pk).exists())
