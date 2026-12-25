import logging

from django.contrib.auth import get_user_model
from django.db import transaction

from .models import UserNotification
from .services import send_to_user

logger = logging.getLogger(__name__)


def _normalize_event(event):
    return str(event).strip().upper()


def _notification_data(data):
    return {str(key): value for key, value in (data or {}).items()}


def _dedupe_key(event, recipient_id, business_key):
    if not business_key:
        raise ValueError("A notification business_key is required.")
    return f"{event}:recipient:{recipient_id}:{business_key}"


def _dispatch_notification(notification_id, allowed_roles=None):
    notification = None
    try:
        notification = (
            UserNotification.objects.select_related("recipient")
            .filter(pk=notification_id)
            .first()
        )
        if notification is None:
            return
        recipient = notification.recipient
        if not recipient.is_active:
            return
        if allowed_roles is not None and recipient.role not in allowed_roles:
            return

        data = {
            str(key): str(value)
            for key, value in (notification.data or {}).items()
        }
        data["notification_id"] = str(notification.pk)
        send_to_user(
            recipient,
            notification.title,
            notification.body,
            data,
        )
    except Exception as exc:
        logger.warning(
            "Notification dispatch failed (event=%s, notification_id=%s, "
            "error_type=%s)",
            notification.event if notification is not None else "unknown",
            notification_id,
            type(exc).__name__,
        )


def _persist_and_schedule(
    *,
    recipient,
    event,
    category,
    title,
    body,
    data,
    business_key,
    allowed_roles=None,
):
    event = _normalize_event(event)
    notification_data = _notification_data(data)
    dedupe_key = _dedupe_key(event, recipient.pk, business_key)

    try:
        notification, created = UserNotification.objects.get_or_create(
            dedupe_key=dedupe_key,
            defaults={
                "recipient": recipient,
                "event": event,
                "category": category,
                "title": title,
                "body": body,
                "data": notification_data,
            },
        )
    except Exception:
        logger.exception(
            "Notification history persistence failed "
            "(event=%s, recipient_id=%s)",
            event,
            recipient.pk,
        )
        raise

    if created:
        transaction.on_commit(
            lambda notification_id=notification.pk, roles=allowed_roles: (
                _dispatch_notification(notification_id, roles)
            )
        )
    return notification, created


def schedule_customer_notification(
    event,
    user_id,
    title,
    body,
    data=None,
    allowed_roles=None,
    *,
    category,
    business_key,
):
    """Persist a customer notification and dispatch it after commit."""
    User = get_user_model()
    recipients = User.objects.filter(pk=user_id, is_active=True)
    if allowed_roles is not None:
        recipients = recipients.filter(role__in=allowed_roles)
    recipient = recipients.first()
    if recipient is None:
        return None, False

    return _persist_and_schedule(
        recipient=recipient,
        event=event,
        category=category,
        title=title,
        body=body,
        data=data,
        business_key=business_key,
        allowed_roles=allowed_roles,
    )


def schedule_delivery_notification(
    event,
    delivery_user_id,
    title,
    body,
    data=None,
    *,
    category=UserNotification.Category.DELIVERY,
    business_key,
):
    """Persist a delivery-person notification and dispatch it after commit."""
    User = get_user_model()
    recipient = User.objects.filter(
        pk=delivery_user_id,
        is_active=True,
    ).first()
    if recipient is None:
        return None, False

    return _persist_and_schedule(
        recipient=recipient,
        event=event,
        category=category,
        title=title,
        body=body,
        data=data,
        business_key=business_key,
    )


def schedule_notification(
    event,
    title,
    body,
    data=None,
    include_admins=False,
    *,
    category,
    business_key,
):
    """Persist one admin notification per eligible user and dispatch after commit."""
    if not include_admins:
        return []

    User = get_user_model()
    allowed_roles = [User.Role.ADMIN, User.Role.SUPERADMIN]
    recipients = User.objects.filter(
        is_active=True,
        role__in=allowed_roles,
    )
    notifications = []
    for recipient in recipients:
        notification, _created = _persist_and_schedule(
            recipient=recipient,
            event=event,
            category=category,
            title=title,
            body=body,
            data=data,
            business_key=business_key,
            allowed_roles=allowed_roles,
        )
        notifications.append(notification)
    return notifications
