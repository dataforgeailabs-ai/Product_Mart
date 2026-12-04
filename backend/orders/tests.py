from decimal import Decimal
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.db import transaction
from django.test import TestCase
from rest_framework.test import APIClient

from cart.models import Cart, CartItem
from food.models import FoodCategory, FoodItem
from hotels.models import Hotel
from notifications.order_events import schedule_notification
from orders.models import Checkout, Order, OrderItem, Payment
from products.models import Product

User = get_user_model()


class OrderNotificationIntegrationTests(TestCase):
    def setUp(self):
        self.customer_hotel = self.make_hotel("Customer Hotel")
        self.seller_hotel = self.make_hotel(
            "Seller Restaurant", Hotel.HotelType.FOOD_PARTNER
        )
        self.other_seller_hotel = self.make_hotel(
            "Other Restaurant", Hotel.HotelType.FOOD_PARTNER
        )
        self.customer = self.make_user("customer", User.Role.HOTEL, self.customer_hotel)
        self.restaurant_staff = self.make_user("restaurant", User.Role.HOTEL, self.seller_hotel)
        self.other_restaurant_staff = self.make_user(
            "other-restaurant", User.Role.HOTEL, self.other_seller_hotel
        )
        self.admin = self.make_user("admin", User.Role.ADMIN)
        self.superadmin = self.make_user("superadmin", User.Role.SUPERADMIN)
        self.delivery = self.make_user("delivery", User.Role.DELIVERY)

        self.product = Product.objects.create(
            name="Paper Cups", sku="CUPS-1", price=Decimal("5.00"), stock_quantity=100
        )
        self.food_category = FoodCategory.objects.create(name="Meals")
        self.food = FoodItem.objects.create(
            hotel=self.seller_hotel,
            category=self.food_category,
            name="Lunch",
            price=Decimal("12.00"),
        )
        self.client = APIClient()

    @staticmethod
    def make_hotel(name, hotel_type=Hotel.HotelType.CUSTOMER_HOTEL):
        return Hotel.objects.create(
            name=name,
            contact_person="Owner",
            phone="9000000000",
            email=f"{name.lower().replace(' ', '-')}@example.com",
            address="1 Main Street",
            city="City",
            state="State",
            pin_code="123456",
            property_type="Hotel",
            hotel_type=hotel_type,
        )

    @staticmethod
    def make_user(username, role, hotel=None):
        return User.objects.create_user(
            username=username,
            email=f"{username}@example.com",
            password="test-password-123",
            role=role,
            hotel=hotel,
        )

    def make_checkout(self, delivery_status=Checkout.DeliveryStatus.PENDING):
        checkout = Checkout.objects.create(
            checkout_no=f"CHK-{Checkout.objects.count() + 1}",
            customer_hotel=self.customer_hotel,
            placed_by=self.customer,
            total=Decimal("20.00"),
            collectable_amount=Decimal("20.00"),
            delivery_status=delivery_status,
        )
        Payment.objects.create(
            checkout=checkout,
            method=Payment.Method.COD,
            amount=Decimal("20.00"),
            status=Payment.Status.PENDING,
        )
        return checkout

    def make_order(self, order_type=Order.OrderType.PRODUCT, status=Order.Status.PENDING, checkout=None):
        checkout = checkout or self.make_checkout()
        order = Order.objects.create(
            order_no=f"ORD-{Order.objects.count() + 1}",
            checkout=checkout,
            order_type=order_type,
            hotel=self.customer_hotel,
            seller_hotel=self.seller_hotel if order_type == Order.OrderType.FOOD else None,
            placed_by=self.customer,
            subtotal=Decimal("20.00"),
            total=Decimal("20.00"),
            status=status,
        )
        OrderItem.objects.create(
            order=order,
            product=self.product if order_type == Order.OrderType.PRODUCT else None,
            food_item=self.food if order_type == Order.OrderType.FOOD else None,
            quantity=1,
            unit_price=Decimal("20.00"),
            line_total=Decimal("20.00"),
        )
        return order

    def captured_sends(self, mock):
        return [call.args[0].pk for call in mock.call_args_list]

    def test_new_product_order_notifies_admins(self):
        cart = Cart.objects.create(user=self.customer)
        CartItem.objects.create(cart=cart, item_type="PRODUCT", product=self.product, quantity=1)
        self.client.force_authenticate(self.customer)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post("/api/orders/checkout/", {"payment_method": "COD"}, format="json")
        self.assertEqual(response.status_code, 201, response.data)
        self.assertCountEqual(self.captured_sends(send), [self.admin.pk, self.superadmin.pk])

    def test_new_food_order_notifies_seller_staff_and_admins_only(self):
        cart = Cart.objects.create(user=self.customer)
        CartItem.objects.create(cart=cart, item_type="FOOD", food_item=self.food, quantity=1)
        self.client.force_authenticate(self.customer)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post("/api/orders/checkout/", {"payment_method": "COD"}, format="json")
        self.assertEqual(response.status_code, 201, response.data)
        self.assertCountEqual(
            self.captured_sends(send),
            [self.restaurant_staff.pk, self.admin.pk, self.superadmin.pk],
        )
        self.assertNotIn(self.other_restaurant_staff.pk, self.captured_sends(send))

    def test_product_confirmation_notifies_customer(self):
        order = self.make_order()
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(f"/api/orders/{order.pk}/confirm/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(self.captured_sends(send), [self.customer.pk])

    def test_food_confirmation_notifies_customer(self):
        order = self.make_order(Order.OrderType.FOOD)
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(f"/api/orders/{order.pk}/confirm/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(self.captured_sends(send), [self.customer.pk])

    def test_rejection_notifies_customer(self):
        order = self.make_order()
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(f"/api/orders/{order.pk}/reject/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(self.captured_sends(send), [self.customer.pk])

    def test_product_packed_notifies_customer_once(self):
        order = self.make_order(status=Order.Status.CONFIRMED)
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(
                f"/api/orders/{order.pk}/status/", {"status": Order.Status.PACKED}, format="json"
            )
            repeated = self.client.post(
                f"/api/orders/{order.pk}/status/", {"status": Order.Status.PACKED}, format="json"
            )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(repeated.status_code, 400)
        self.assertEqual(self.captured_sends(send), [self.customer.pk])

    def test_food_preparing_and_ready_notify_customer(self):
        order = self.make_order(Order.OrderType.FOOD, Order.Status.CONFIRMED)
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            preparing = self.client.post(
                f"/api/orders/{order.pk}/status/", {"status": Order.Status.PREPARING}, format="json"
            )
            ready = self.client.post(
                f"/api/orders/{order.pk}/status/", {"status": Order.Status.READY}, format="json"
            )
        self.assertEqual(preparing.status_code, 200)
        self.assertEqual(ready.status_code, 200)
        self.assertEqual(self.captured_sends(send), [self.customer.pk, self.customer.pk])

    def test_checkout_dispatch_sends_one_customer_notification(self):
        checkout = self.make_checkout(Checkout.DeliveryStatus.READY)
        checkout.assigned_delivery = self.delivery
        checkout.save(update_fields=["assigned_delivery"])
        first = self.make_order(status=Order.Status.PACKED, checkout=checkout)
        second = self.make_order(Order.OrderType.FOOD, Order.Status.READY, checkout)
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(
                f"/api/orders/checkouts/{checkout.pk}/delivery-status/",
                {"status": Checkout.DeliveryStatus.OUT_FOR_DELIVERY},
                format="json",
            )
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(self.captured_sends(send), [self.customer.pk])
        self.assertEqual(send.call_args.args[3]["checkout_id"], str(checkout.pk))
        self.assertCountEqual(
            send.call_args.args[3]["order_ids"].split(","),
            [str(first.pk), str(second.pk)],
        )

    def test_checkout_delivery_sends_one_customer_notification(self):
        checkout = self.make_checkout(Checkout.DeliveryStatus.OUT_FOR_DELIVERY)
        checkout.assigned_delivery = self.delivery
        checkout.save(update_fields=["assigned_delivery"])
        self.make_order(status=Order.Status.OUT_FOR_DELIVERY, checkout=checkout)
        self.make_order(Order.OrderType.FOOD, Order.Status.OUT_FOR_DELIVERY, checkout)
        self.client.force_authenticate(self.delivery)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(
                f"/api/orders/checkouts/{checkout.pk}/delivery-status/",
                {"status": Checkout.DeliveryStatus.DELIVERED},
                format="json",
            )
        self.assertEqual(response.status_code, 200, response.data)
        self.assertEqual(self.captured_sends(send), [self.customer.pk])

    def test_product_customer_cancellation_notifies_customer_and_admins(self):
        order = self.make_order()
        self.client.force_authenticate(self.customer)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(f"/api/orders/{order.pk}/cancel/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertCountEqual(
            self.captured_sends(send),
            [self.customer.pk, self.admin.pk, self.superadmin.pk],
        )

    def test_food_customer_cancellation_notifies_customer_seller_and_admins(self):
        order = self.make_order(Order.OrderType.FOOD)
        self.client.force_authenticate(self.customer)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(f"/api/orders/{order.pk}/cancel/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertCountEqual(
            self.captured_sends(send),
            [self.customer.pk, self.restaurant_staff.pk, self.admin.pk, self.superadmin.pk],
        )
        self.assertNotIn(self.other_restaurant_staff.pk, self.captured_sends(send))

    def test_admin_food_cancellation_notifies_customer_and_seller_not_admins(self):
        order = self.make_order(Order.OrderType.FOOD)
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            response = self.client.post(f"/api/orders/{order.pk}/cancel/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        self.assertCountEqual(
            self.captured_sends(send), [self.customer.pk, self.restaurant_staff.pk]
        )

    def test_rollback_does_not_send_notification(self):
        with self.captureOnCommitCallbacks(execute=True) as callbacks, patch(
            "notifications.order_events.services.send_to_user"
        ) as send:
            try:
                with transaction.atomic():
                    schedule_notification(
                        event="rollback-test",
                        title="Test",
                        body="Test",
                        data={"event": "rollback-test"},
                        user_ids=(self.customer.pk,),
                    )
                    raise RuntimeError("roll back")
            except RuntimeError:
                pass
        self.assertEqual(callbacks, [])
        send.assert_not_called()

    def test_firebase_delivery_failure_does_not_break_confirmation(self):
        order = self.make_order()
        self.client.force_authenticate(self.admin)
        with self.captureOnCommitCallbacks(execute=True), patch(
            "notifications.order_events.services.send_to_user",
            side_effect=RuntimeError("Firebase unavailable"),
        ):
            response = self.client.post(f"/api/orders/{order.pk}/confirm/", {}, format="json")
        self.assertEqual(response.status_code, 200, response.data)
        order.refresh_from_db()
        self.assertEqual(order.status, Order.Status.CONFIRMED)
