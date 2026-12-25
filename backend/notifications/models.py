import hashlib

from django.conf import settings
from django.db import models


class DeviceToken(models.Model):
    class Platform(models.TextChoices):
        ANDROID = "ANDROID", "Android"
        IOS = "IOS", "iOS"
        WEB = "WEB", "Web"
        OTHER = "OTHER", "Other"

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name="device_tokens")
    token = models.TextField()
    token_hash = models.CharField(max_length=64, unique=True, editable=False)
    platform = models.CharField(max_length=10, choices=Platform.choices, default=Platform.ANDROID)
    device_name = models.CharField(max_length=150, blank=True)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-updated_at"]

    @staticmethod
    def hash_token(token):
        return hashlib.sha256(token.encode("utf-8")).hexdigest()

    def save(self, *args, **kwargs):
        self.token_hash = self.hash_token(self.token)
        update_fields = kwargs.get("update_fields")
        if update_fields is not None and "token" in update_fields:
            kwargs["update_fields"] = set(update_fields) | {"token_hash"}
        super().save(*args, **kwargs)

    def __str__(self):
        return f"DeviceToken(user_id={self.user_id}, platform={self.platform})"


class UserNotification(models.Model):
    class Category(models.TextChoices):
        ORDERS = "ORDERS", "Orders"
        DELIVERY = "DELIVERY", "Delivery"
        PRODUCTS = "PRODUCTS", "Products"

    recipient = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="notifications",
    )
    event = models.CharField(max_length=100)
    category = models.CharField(max_length=20, choices=Category.choices)
    title = models.CharField(max_length=255)
    body = models.TextField()
    data = models.JSONField(default=dict)
    read_at = models.DateTimeField(null=True, blank=True)
    dedupe_key = models.CharField(max_length=249, unique=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(
                fields=["recipient", "-created_at"],
                name="notif_rec_created_idx",
            ),
            models.Index(
                fields=["recipient", "read_at"],
                name="notif_rec_read_idx",
            ),
            models.Index(
                fields=["recipient", "category"],
                name="notif_rec_cat_idx",
            ),
        ]

    def __str__(self):
        return f"{self.event} notification for user {self.recipient_id}"
