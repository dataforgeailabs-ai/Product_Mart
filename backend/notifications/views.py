from django.db import IntegrityError, transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import generics, serializers, status
from rest_framework.pagination import PageNumberPagination
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import DeviceToken, UserNotification
from .serializers import (
    BulkNotificationDeleteSerializer,
    DeviceRegistrationSerializer,
    UserNotificationSerializer,
)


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
                device = DeviceToken.objects.select_for_update().filter(token_hash=token_hash).first()
                if device is not None:
                    if device.user_id != request.user.pk:
                        return Response({"detail": "This device token is already registered to another account."}, status=status.HTTP_409_CONFLICT)
                    device.token = token
                    device.platform = values.get("platform", DeviceToken.Platform.ANDROID)
                    device.device_name = values.get("device_name", "")
                    device.is_active = True
                    device.save(update_fields=["token", "token_hash", "platform", "device_name", "is_active", "updated_at"])
                    created = False
                else:
                    device = DeviceToken.objects.create(user=request.user, token=token, platform=values.get("platform", DeviceToken.Platform.ANDROID), device_name=values.get("device_name", ""), is_active=True)
                    created = True
        except IntegrityError:
            device = DeviceToken.objects.filter(token_hash=token_hash).first()
            if device is None or device.user_id != request.user.pk:
                return Response({"detail": "This device token is already registered to another account."}, status=status.HTTP_409_CONFLICT)
            device.token = token
            device.platform = values.get("platform", DeviceToken.Platform.ANDROID)
            device.device_name = values.get("device_name", "")
            device.is_active = True
            device.save(update_fields=["token", "token_hash", "platform", "device_name", "is_active", "updated_at"])
            created = False
        return Response({"message": "Device registered.", "device_id": device.pk, "created": created}, status=status.HTTP_201_CREATED if created else status.HTTP_200_OK)


class UnregisterDeviceView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        token = request.data.get("token")
        if not isinstance(token, str) or not token.strip():
            return Response({"token": ["A non-empty FCM token is required."]}, status=status.HTTP_400_BAD_REQUEST)
        deleted, _ = DeviceToken.objects.filter(user=request.user, token_hash=DeviceToken.hash_token(token.strip())).delete()
        return Response({"message": "Device unregistered." if deleted else "Device was not registered to this account."}, status=status.HTTP_200_OK if deleted else status.HTTP_404_NOT_FOUND)


class UserNotificationPagination(PageNumberPagination):
    page_size = 20
    page_size_query_param = "page_size"
    max_page_size = 100


class UserNotificationListView(generics.ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = UserNotificationSerializer
    pagination_class = UserNotificationPagination

    def get_queryset(self):
        queryset = UserNotification.objects.filter(
            recipient=self.request.user
        ).order_by("-created_at", "-pk")

        category = self.request.query_params.get("category")
        if category is not None:
            if category not in UserNotification.Category.values:
                raise serializers.ValidationError(
                    {"category": "Invalid notification category."}
                )
            queryset = queryset.filter(category=category)

        read_filter = self.request.query_params.get("read")
        if read_filter is not None:
            read_filter = read_filter.lower()
            if read_filter not in {"true", "false"}:
                raise serializers.ValidationError(
                    {"read": "Use 'true' or 'false'."}
                )
            queryset = queryset.filter(read_at__isnull=(read_filter == "false"))

        return queryset


class UnreadNotificationCountView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        unread_count = UserNotification.objects.filter(
            recipient=request.user,
            read_at__isnull=True,
        ).count()
        return Response({"unread_count": unread_count})


class MarkNotificationReadView(APIView):
    permission_classes = [IsAuthenticated]

    def patch(self, request, pk):
        notification = get_object_or_404(
            UserNotification,
            pk=pk,
            recipient=request.user,
        )
        if notification.read_at is None:
            notification.read_at = timezone.now()
            notification.save(update_fields=["read_at"])
        return Response(UserNotificationSerializer(notification).data)


class MarkAllNotificationsReadView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        updated_count = UserNotification.objects.filter(
            recipient=request.user,
            read_at__isnull=True,
        ).update(read_at=timezone.now())
        return Response({"updated_count": updated_count})


class DeleteNotificationView(APIView):
    permission_classes = [IsAuthenticated]

    def delete(self, request, pk):
        notification = get_object_or_404(
            UserNotification,
            pk=pk,
            recipient=request.user,
        )
        notification.delete()
        return Response({"deleted_count": 1})


class BulkDeleteNotificationsView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = BulkNotificationDeleteSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        ids = set(serializer.validated_data["ids"])
        deleted_count, _details = UserNotification.objects.filter(
            recipient=request.user,
            pk__in=ids,
        ).delete()
        return Response({"deleted_count": deleted_count})


class DeleteAllNotificationsView(APIView):
    permission_classes = [IsAuthenticated]

    def delete(self, request):
        deleted_count, _details = UserNotification.objects.filter(
            recipient=request.user
        ).delete()
        return Response({"deleted_count": deleted_count})
