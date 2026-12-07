import hashlib
import hmac
import json
from decimal import Decimal
from unittest.mock import patch

from django.test import TestCase, override_settings
from rest_framework.test import APIClient

from accounts.models import User
from hotels.models import Hotel
from .models import Checkout, Order, Payment, RefundRequest, RazorpayWebhookEvent


@override_settings(RAZORPAY_WEBHOOK_SECRET="test-webhook-secret")
class RazorpayWebhookTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.hotel = Hotel.objects.create(
            name="Test Hotel", contact_person="Tester", phone="1234567890",
            email="hotel@example.test", address="Test", city="Test",
            state="Test", pin_code="000000", property_type="Hotel",
        )
        self.user = User.objects.create_user(
            username="webhook-test", email="user@example.test", password="x",
            role=User.Role.HOTEL, hotel=self.hotel,
        )
        self.checkout = Checkout.objects.create(
            checkout_no="CHK-WEBHOOK-1", customer_hotel=self.hotel,
            placed_by=self.user, total=Decimal("100.00"),
            collectable_amount=Decimal("100.00"),
        )
        self.order = Order.objects.create(
            order_no="ORD-WEBHOOK-1", checkout=self.checkout,
            hotel=self.hotel, placed_by=self.user,
            total=Decimal("100.00"),
        )
        self.payment = Payment.objects.create(
            checkout=self.checkout, method=Payment.Method.UPI,
            link_id="order_test", amount=Decimal("100.00"),
        )

    def send_event(self, name, entity, event_id="evt_test", valid_signature=True, signature_present=True):
        payload = {"id": event_id, "event": name, "payload": {("payment" if name.startswith("payment.") else "refund"): {"entity": entity}}}
        body = json.dumps(payload, separators=(",", ":")).encode()
        signature = hmac.new(b"test-webhook-secret", body, hashlib.sha256).hexdigest()
        if not valid_signature:
            signature = "bad-signature"
        headers = {"HTTP_X_RAZORPAY_EVENT_ID": event_id}
        if signature_present:
            headers["HTTP_X_RAZORPAY_SIGNATURE"] = signature
        return self.client.post("/api/orders/razorpay/webhook/", body, content_type="application/json", **headers)

    @patch("orders.views.razorpay_client")
    def test_valid_payment_captured(self, client_mock):
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "INR", "status": "captured"})
        self.assertEqual(response.status_code, 200)
        self.payment.refresh_from_db(); self.checkout.refresh_from_db(); self.order.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PAID)
        self.assertEqual(self.checkout.payment_status, Checkout.PaymentStatus.PAID)
        self.assertEqual(self.order.payment_status, Order.PaymentStatus.PAID)

    def test_capture_does_not_undo_partial_refund(self):
        self.payment.status = Payment.Status.PARTIALLY_REFUNDED
        self.payment.payment_id = "pay_test"
        self.payment.save()
        self.checkout.payment_status = Checkout.PaymentStatus.PARTIALLY_REFUNDED
        self.checkout.save()
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "INR", "status": "captured"})
        self.assertEqual(response.status_code, 200)
        self.payment.refresh_from_db(); self.checkout.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PARTIALLY_REFUNDED)
        self.assertEqual(self.checkout.payment_status, Checkout.PaymentStatus.PARTIALLY_REFUNDED)

    def test_capture_does_not_undo_full_refund(self):
        self.payment.status = Payment.Status.REFUNDED
        self.payment.payment_id = "pay_test"
        self.payment.save()
        self.checkout.payment_status = Checkout.PaymentStatus.REFUNDED
        self.checkout.save()
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "INR", "status": "captured"})
        self.assertEqual(response.status_code, 200)
        self.payment.refresh_from_db(); self.checkout.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.REFUNDED)
        self.assertEqual(self.checkout.payment_status, Checkout.PaymentStatus.REFUNDED)

    def test_refunded_capture_with_wrong_amount_is_rejected(self):
        self.payment.status = Payment.Status.REFUNDED
        self.payment.payment_id = "pay_test"
        self.payment.save()
        self.checkout.payment_status = Checkout.PaymentStatus.REFUNDED
        self.checkout.save()
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 9999, "currency": "INR", "status": "captured"})
        self.assertEqual(response.status_code, 500)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.REFUNDED)
        self.assertEqual(RazorpayWebhookEvent.objects.get().status, RazorpayWebhookEvent.Status.FAILED)

    def test_refunded_capture_with_wrong_currency_is_rejected(self):
        self.payment.status = Payment.Status.REFUNDED
        self.payment.payment_id = "pay_test"
        self.payment.save()
        self.checkout.payment_status = Checkout.PaymentStatus.REFUNDED
        self.checkout.save()
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "USD", "status": "captured"})
        self.assertEqual(response.status_code, 500)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.REFUNDED)
        self.assertEqual(RazorpayWebhookEvent.objects.get().status, RazorpayWebhookEvent.Status.FAILED)

    def test_capture_requires_captured_entity_status(self):
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "INR"})
        self.assertEqual(response.status_code, 500)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PENDING)

    def test_invalid_signature(self):
        response = self.send_event("payment.captured", {}, valid_signature=False)
        self.assertEqual(response.status_code, 400)

    def test_missing_signature(self):
        response = self.send_event("payment.captured", {}, signature_present=False)
        self.assertEqual(response.status_code, 400)

    def test_duplicate_event_delivery(self):
        entity = {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "INR", "status": "captured"}
        self.assertEqual(self.send_event("payment.captured", entity).status_code, 200)
        self.assertEqual(self.send_event("payment.captured", entity).status_code, 200)
        self.assertEqual(RazorpayWebhookEvent.objects.count(), 1)

    def test_payment_failed_keeps_pending_payment(self):
        response = self.send_event("payment.failed", {"id": "pay_test", "order_id": "order_test"})
        self.assertEqual(response.status_code, 200)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PENDING)

    def test_failed_event_does_not_overwrite_paid_payment(self):
        self.payment.status = Payment.Status.PAID
        self.payment.payment_id = "pay_test"
        self.payment.save()
        response = self.send_event("payment.failed", {"id": "pay_test", "order_id": "order_test"})
        self.assertEqual(response.status_code, 200)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PAID)

    def create_refund(self):
        self.payment.status = Payment.Status.PAID
        self.payment.payment_id = "pay_test"
        self.payment.save()
        return RefundRequest.objects.create(
            checkout=self.checkout, order=self.order, payment=self.payment,
            amount=Decimal("100.00"), reason="test", status=RefundRequest.Status.PROCESSING,
            requested_by=self.user, razorpay_refund_id="rfnd_test",
        )

    def test_refund_processed(self):
        refund = self.create_refund()
        response = self.send_event("refund.processed", {"id": "rfnd_test", "payment_id": "pay_test", "amount": 10000})
        self.assertEqual(response.status_code, 200)
        refund.refresh_from_db(); self.checkout.refresh_from_db(); self.payment.refresh_from_db()
        self.assertEqual(refund.status, RefundRequest.Status.PROCESSED)
        self.assertEqual(self.checkout.payment_status, Checkout.PaymentStatus.REFUNDED)
        self.assertEqual(self.payment.status, Payment.Status.REFUNDED)

    def test_refund_failed(self):
        refund = self.create_refund()
        response = self.send_event("refund.failed", {"id": "rfnd_test", "payment_id": "pay_test", "amount": 10000})
        self.assertEqual(response.status_code, 200)
        refund.refresh_from_db()
        self.assertEqual(refund.status, RefundRequest.Status.FAILED)

    def test_refund_processed_rejects_pending_request_and_can_retry(self):
        refund = self.create_refund()
        refund.status = RefundRequest.Status.PENDING
        refund.save()
        first = self.send_event("refund.processed", {"id": "rfnd_test", "payment_id": "pay_test", "amount": 10000})
        self.assertEqual(first.status_code, 500)
        refund.refresh_from_db()
        self.assertEqual(refund.status, RefundRequest.Status.PENDING)
        retry = self.send_event("refund.processed", {"id": "rfnd_test", "payment_id": "pay_test", "amount": 10000}, event_id="evt_retry")
        self.assertEqual(retry.status_code, 500)
        self.assertEqual(RazorpayWebhookEvent.objects.get(event_id="evt_retry").status, RazorpayWebhookEvent.Status.FAILED)

    def test_refund_failed_rejects_pending_request(self):
        refund = self.create_refund()
        refund.status = RefundRequest.Status.PENDING
        refund.save()
        response = self.send_event("refund.failed", {"id": "rfnd_test", "payment_id": "pay_test", "amount": 10000})
        self.assertEqual(response.status_code, 500)
        refund.refresh_from_db()
        self.assertEqual(refund.status, RefundRequest.Status.PENDING)

    def test_unknown_event_is_acknowledged(self):
        response = self.send_event("some.future.event", {})
        self.assertEqual(response.status_code, 200)
        self.assertEqual(RazorpayWebhookEvent.objects.get().status, RazorpayWebhookEvent.Status.PROCESSED)

    def test_amount_mismatch_rejected(self):
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 9999, "currency": "INR", "status": "captured"})
        self.assertEqual(response.status_code, 500)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PENDING)

    def test_currency_mismatch_rejected(self):
        response = self.send_event("payment.captured", {"id": "pay_test", "order_id": "order_test", "amount": 10000, "currency": "USD", "status": "captured"})
        self.assertEqual(response.status_code, 500)
        self.payment.refresh_from_db()
        self.assertEqual(self.payment.status, Payment.Status.PENDING)
