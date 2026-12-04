from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

from .models import DeviceToken
from . import services

User = get_user_model()


class DeviceTokenAPITests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="device-user",
            email="device-user@example.com",
            password="test-password-123",
        )
        self.other_user = User.objects.create_user(
            username="other-user",
            email="other-user@example.com",
            password="test-password-123",
        )
        self.client = APIClient()
        self.client.force_authenticate(self.user)

    def test_register_device(self):
        response = self.client.post(
            "/api/notifications/register-device/",
            {"token": "fcm-token-one", "platform": "ANDROID", "device_name": "Pixel"},
            format="json",
        )
        self.assertEqual(response.status_code, 201)
        device = DeviceToken.objects.get(token="fcm-token-one")
        self.assertEqual(device.user, self.user)
        self.assertTrue(device.is_active)

    def test_duplicate_registration_updates_existing_device(self):
        first = self.client.post(
            "/api/notifications/register-device/",
            {"token": "fcm-token-one", "platform": "ANDROID"},
            format="json",
        )
        device_id = first.data["device_id"]
        second = self.client.post(
            "/api/notifications/register-device/",
            {"token": "fcm-token-one", "platform": "IOS", "device_name": "iPhone"},
            format="json",
        )
        self.assertEqual(second.status_code, 200)
        self.assertEqual(DeviceToken.objects.filter(token="fcm-token-one").count(), 1)
        device = DeviceToken.objects.get(pk=device_id)
        self.assertEqual(device.platform, DeviceToken.Platform.IOS)
        self.assertEqual(device.device_name, "iPhone")

    def test_user_cannot_claim_token_owned_by_another_user(self):
        DeviceToken.objects.create(user=self.other_user, token="owned-token")
        response = self.client.post(
            "/api/notifications/register-device/",
            {"token": "owned-token", "platform": "ANDROID"},
            format="json",
        )
        self.assertEqual(response.status_code, 409)
        self.assertEqual(DeviceToken.objects.get(token="owned-token").user, self.other_user)

    def test_unregister_only_removes_calling_users_token(self):
        own = DeviceToken.objects.create(user=self.user, token="own-token")
        other = DeviceToken.objects.create(user=self.other_user, token="other-token")
        response = self.client.post(
            "/api/notifications/unregister-device/",
            {"token": other.token},
            format="json",
        )
        self.assertEqual(response.status_code, 404)
        self.assertTrue(DeviceToken.objects.filter(pk=own.pk).exists())
        self.assertTrue(DeviceToken.objects.filter(pk=other.pk).exists())

    def test_unregister_own_device(self):
        device = DeviceToken.objects.create(user=self.user, token="own-token")
        response = self.client.post(
            "/api/notifications/unregister-device/",
            {"token": device.token},
            format="json",
        )
        self.assertEqual(response.status_code, 200)
        self.assertFalse(DeviceToken.objects.filter(pk=device.pk).exists())

    def test_register_requires_authentication(self):
        self.client.force_authenticate(user=None)
        response = self.client.post(
            "/api/notifications/register-device/",
            {"token": "fcm-token-one"},
            format="json",
        )
        self.assertEqual(response.status_code, 401)


class NotificationServiceTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="service-user",
            email="service-user@example.com",
            password="test-password-123",
        )
        self.device = DeviceToken.objects.create(user=self.user, token="secret-token")

    @patch("notifications.services._send_one", side_effect=RuntimeError("private details"))
    def test_send_failure_returns_false_without_raising(self, mocked_send):
        with self.assertLogs("notifications.services", level="WARNING") as logs:
            result = services.send_to_device(self.device, "Title", "Body")
        self.assertFalse(result)
        self.assertNotIn(self.device.token, " ".join(logs.output))
        mocked_send.assert_called_once()

    @patch("notifications.services._send_one")
    def test_invalid_token_is_deactivated(self, mocked_send):
        from firebase_admin import messaging

        mocked_send.side_effect = messaging.UnregisteredError("gone")
        self.assertFalse(services.send_to_device(self.device, "Title", "Body"))
        self.device.refresh_from_db()
        self.assertFalse(self.device.is_active)

    @patch("notifications.services._send_one")
    def test_send_to_user_sends_to_active_devices(self, mocked_send):
        DeviceToken.objects.create(user=self.user, token="second-token")
        DeviceToken.objects.create(user=self.user, token="inactive-token", is_active=False)
        result = services.send_to_user(self.user, "Title", "Body", {"order_id": 3})
        self.assertEqual(result, {"sent": 2, "failed": 0})
        self.assertEqual(mocked_send.call_count, 2)
