from rest_framework import serializers

from .models import DeviceToken, UserNotification


class DeviceRegistrationSerializer(serializers.ModelSerializer):
    class Meta:
        model = DeviceToken
        fields = ("token", "platform", "device_name")
        extra_kwargs = {
            "token": {"write_only": True, "trim_whitespace": True},
            "device_name": {"required": False, "allow_blank": True},
            "platform": {"required": False},
        }

    def validate_token(self, value):
        value = value.strip()
        if not value:
            raise serializers.ValidationError("A non-empty FCM token is required.")
        return value


class UserNotificationSerializer(serializers.ModelSerializer):
    class Meta:
        model = UserNotification
        fields = (
            "id",
            "event",
            "category",
            "title",
            "body",
            "data",
            "read_at",
            "created_at",
        )
        read_only_fields = fields


class StrictPositiveIntegerField(serializers.IntegerField):
    def to_internal_value(self, data):
        if isinstance(data, bool) or not isinstance(data, int):
            raise serializers.ValidationError("Each ID must be an integer.")
        return super().to_internal_value(data)


class BulkNotificationDeleteSerializer(serializers.Serializer):
    ids = serializers.ListField(
        child=StrictPositiveIntegerField(min_value=1),
        allow_empty=False,
    )
