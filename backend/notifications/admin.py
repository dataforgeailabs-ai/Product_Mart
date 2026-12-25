from django.contrib import admin

from .models import DeviceToken


@admin.register(DeviceToken)
class DeviceTokenAdmin(admin.ModelAdmin):
    list_display = ("id", "user", "platform", "device_name", "is_active", "updated_at")
    list_filter = ("platform", "is_active")
    search_fields = ("user__username", "user__email", "device_name")
    readonly_fields = ("token_hash", "created_at", "updated_at")
