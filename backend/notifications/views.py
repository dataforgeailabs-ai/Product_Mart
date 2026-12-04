from django.db import IntegrityError, transaction
from rest_framework import status
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import DeviceToken
from .serializers import DeviceRegistrationSerializer


class RegisterDeviceView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = DeviceRegistrationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        token = values["token"]
        token_hash = DeviceToken.hash_token(token)

        try:
            with transaction.atomic():
                device = DeviceToken.objects.select_for_update().filter(
                    token_hash=token_hash,
                ).first()
                if device is not None:
                    if device.user_id != request.user.pk:
                        return Response(
                            {"detail": "This device token is already registered to another account."},
                            status=status.HTTP_409_CONFLICT,
                        )
                    device.token = token
                    device.platform = values.get("platform", DeviceToken.Platform.ANDROID)
                    device.device_name = values.get("device_name", "")
                    device.is_active = True
                    device.save(update_fields=["token", "token_hash", "platform", "device_name", "is_active", "updated_at"])
                    created = False
                else:
                    device = DeviceToken.objects.create(
                        token=token,
                        user=request.user,
                        platform=values.get("platform", DeviceToken.Platform.ANDROID),
                        device_name=values.get("device_name", ""),
                        is_active=True,
                    )
                    created = True
        except IntegrityError:
            # A concurrent registration may have inserted this digest first.
            device = DeviceToken.objects.filter(token_hash=token_hash).first()
            if device is None or device.user_id != request.user.pk:
                return Response(
                    {"detail": "This device token is already registered to another account."},
                    status=status.HTTP_409_CONFLICT,
                )
            device.token = token
            device.platform = values.get("platform", DeviceToken.Platform.ANDROID)
            device.device_name = values.get("device_name", "")
            device.is_active = True
            device.save(update_fields=["token", "token_hash", "platform", "device_name", "is_active", "updated_at"])
            created = False

        return Response(
            {"message": "Device registered.", "device_id": device.pk, "created": created},
            status=status.HTTP_201_CREATED if created else status.HTTP_200_OK,
        )


class UnregisterDeviceView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        token = request.data.get("token")
        if not isinstance(token, str) or not token.strip():
            return Response(
                {"token": ["A non-empty FCM token is required."]},
                status=status.HTTP_400_BAD_REQUEST,
            )

        deleted, _ = DeviceToken.objects.filter(
            user=request.user,
            token_hash=DeviceToken.hash_token(token.strip()),
        ).delete()
        return Response(
            {"message": "Device unregistered." if deleted else "Device was not registered to this account."},
            status=status.HTTP_200_OK if deleted else status.HTTP_404_NOT_FOUND,
        )
