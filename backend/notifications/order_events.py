"""Safely schedule order-related push notifications after database commits."""
import logging

from django.db import transaction

from accounts.models import User
from hotels.models import Hotel
from . import services

logger = logging.getLogger(__name__)


def schedule_notification(
    *,
    event,
    title,
    body,
    data,
    user_ids=(),
    include_admins=False,
    food_hotel_id=None,
):
    """Schedule a role/ownership-scoped notification on the current commit."""
    captured_ids = tuple(set(user_ids))
    captured_data = {str(key): str(value) for key, value in data.items()}

    transaction.on_commit(
        lambda: _deliver_notification(
            event=event,
            title=title,
            body=body,
            data=captured_data,
            user_ids=captured_ids,
            include_admins=include_admins,
            food_hotel_id=food_hotel_id,
        )
    )


def _deliver_notification(*, event, title, body, data, user_ids, include_admins, food_hotel_id):
    recipient_ids = set(user_ids)
    try:
        if include_admins:
            recipient_ids.update(
                User.objects.filter(
                    is_active=True,
                    role__in=[User.Role.ADMIN, User.Role.SUPERADMIN],
                ).values_list("pk", flat=True)
            )

        if food_hotel_id is not None and Hotel.objects.filter(
            pk=food_hotel_id,
            hotel_type=Hotel.HotelType.FOOD_PARTNER,
        ).exists():
            recipient_ids.update(
                User.objects.filter(
                    is_active=True,
                    role=User.Role.HOTEL,
                    hotel_id=food_hotel_id,
                ).values_list("pk", flat=True)
            )

        recipients = User.objects.filter(is_active=True, pk__in=recipient_ids)
        for user in recipients.iterator():
            try:
                services.send_to_user(user, title, body, data)
            except Exception as exc:
                logger.warning(
                    "Push delivery failed (event=%s, error_type=%s)",
                    event,
                    type(exc).__name__,
                )
    except Exception as exc:
        # Order commits must not depend on Firebase or recipient lookup success.
        logger.warning(
            "Push recipient processing failed (event=%s, error_type=%s)",
            event,
            type(exc).__name__,
        )
