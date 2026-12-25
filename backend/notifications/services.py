import logging
import os
from threading import Lock

from django.conf import settings

logger = logging.getLogger(__name__)
_init_lock = Lock()


def get_firebase_app():
    """Return the initialized Firebase app, using ADC or a protected key path."""
    import firebase_admin
    from firebase_admin import credentials

    try:
        return firebase_admin.get_app()
    except ValueError:
        pass

    with _init_lock:
        try:
            return firebase_admin.get_app()
        except ValueError:
            try:
                credential_path = getattr(settings, "FIREBASE_CREDENTIALS_PATH", "")
                if credential_path:
                    if not os.path.isfile(credential_path):
                        raise FileNotFoundError("Configured Firebase credential path is unavailable")
                    credential = credentials.Certificate(credential_path)
                else:
                    credential = credentials.ApplicationDefault()
                return firebase_admin.initialize_app(
                    credential,
                    {"projectId": getattr(settings, "FIREBASE_PROJECT_ID", "mistygo-fa62b")},
                )
            except Exception:
                logger.error("Firebase Admin initialization failed")
                raise


def _send_one(token, title, body, data=None):
    from firebase_admin import messaging

    message = messaging.Message(
        notification=messaging.Notification(title=title, body=body),
        data={str(key): str(value) for key, value in (data or {}).items()},
        token=token,
    )
    return messaging.send(message, app=get_firebase_app())


def _is_invalid_token_error(exc):
    from firebase_admin import exceptions, messaging

    if isinstance(exc, messaging.UnregisteredError):
        return True
    return (
        isinstance(exc, exceptions.InvalidArgumentError)
        and getattr(exc, "code", None) == "invalid-registration-token"
    )


def send_to_device(device, title, body, data=None):
    """Attempt one push. Return False on delivery failure; never raise to callers."""
    try:
        _send_one(device.token, title, body, data)
        return True
    except Exception as exc:
        try:
            invalid_token = _is_invalid_token_error(exc)
        except Exception:
            invalid_token = False
        if invalid_token:
            device.is_active = False
            device.save(update_fields=["is_active", "updated_at"])
            logger.info("Deactivated an invalid FCM device token (device_id=%s)", device.pk)
        else:
            logger.warning("FCM send failed (device_id=%s, error_type=%s)", device.pk, type(exc).__name__)
        return False


def send_to_devices(devices, title, body, data=None):
    sent = failed = 0
    for device in devices:
        if send_to_device(device, title, body, data):
            sent += 1
        else:
            failed += 1
    return {"sent": sent, "failed": failed}


def send_to_user(user, title, body, data=None):
    return send_to_devices(user.device_tokens.filter(is_active=True).iterator(), title, body, data)


def send_to_users(users, title, body, data=None):
    """Send once per active device across users, skipping duplicate token hashes."""
    seen = set()
    devices = []
    for device in (user.device_tokens.filter(is_active=True) for user in users):
        for item in device.iterator():
            if item.token_hash not in seen:
                seen.add(item.token_hash)
                devices.append(item)
    return send_to_devices(devices, title, body, data)
