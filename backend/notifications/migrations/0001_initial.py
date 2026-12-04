# Generated for Firebase device-token support.
import hashlib

from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


def populate_token_hashes(apps, schema_editor):
    DeviceToken = apps.get_model("notifications", "DeviceToken")
    for device in DeviceToken.objects.only("pk", "token").iterator():
        device.token_hash = hashlib.sha256(device.token.encode("utf-8")).hexdigest()
        device.save(update_fields=["token_hash"])


class Migration(migrations.Migration):
    initial = True

    dependencies = [
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="DeviceToken",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("token", models.TextField()),
                ("token_hash", models.CharField(max_length=64, null=True)),
                ("platform", models.CharField(choices=[("ANDROID", "Android"), ("IOS", "iOS"), ("WEB", "Web"), ("OTHER", "Other")], default="ANDROID", max_length=10)),
                ("device_name", models.CharField(blank=True, max_length=150)),
                ("is_active", models.BooleanField(default=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("user", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="device_tokens", to=settings.AUTH_USER_MODEL)),
            ],
            options={"ordering": ["-updated_at"]},
        ),
        migrations.RunPython(populate_token_hashes, migrations.RunPython.noop),
        migrations.AlterField(
            model_name="devicetoken",
            name="token_hash",
            field=models.CharField(editable=False, max_length=64, unique=True),
        ),
    ]
