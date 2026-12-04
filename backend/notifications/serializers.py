from rest_framework import serializers

from .models import DeviceToken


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
