"""Push notifications through Firebase Cloud Messaging topics.

The app subscribes each user to the topic of their municipality
(see areas.topic), e.g. "ileco1_miagao". The full notice, including the
barangay lists, goes in the data payload so the app can tell a user in an
excepted barangay that they are not affected.

Without a service-account file the notifier runs in dry-run mode and only
prints what it would send.
"""

from __future__ import annotations

import json
from dataclasses import asdict
from datetime import datetime

from .areas import topic
from .outage import Outage

KIND_LABEL = {
    "scheduled": "Scheduled interruption",
    "unscheduled": "Unscheduled interruption",
    "emergency": "Emergency interruption",
    "restored": "Power restored",
    "cancelled": "Interruption cancelled",
    "rescheduled": "Interruption rescheduled",
}


def _when(o: Outage) -> str:
    if o.start and o.end:
        s, e = datetime.fromisoformat(o.start), datetime.fromisoformat(o.end)
        return f"{s:%a %b %-d}, {s:%-I:%M %p} - {e:%-I:%M %p}"
    return o.dates[0] if o.dates else ""


def message_for(o: Outage, municipality: str) -> dict:
    area = next(a for a in o.areas if a.municipality == municipality)
    scope = {
        "whole": "whole town",
        "whole_except": f"whole town except {len(area.barangays)} barangays",
        "portion": f"parts: {', '.join(b.name for b in area.barangays[:4])}" + ("..." if len(area.barangays) > 4 else ""),
        "listed": "see details",
    }[area.scope]
    return {
        "topic": topic(municipality),
        "title": f"{KIND_LABEL.get(o.kind, 'Advisory')}: {municipality}",
        "body": " | ".join(x for x in (_when(o), scope) if x),
        # FCM data values must be strings.
        # Only this town's area goes in, to stay under FCM's 4 KB data limit.
        "data": {"outage": json.dumps({**o.to_dict(), "areas": [asdict(area)]}, ensure_ascii=False),
                 "municipality": municipality},
    }


class Notifier:
    def __init__(self, credentials_path: str | None = None):
        self.dry_run = credentials_path is None
        if not self.dry_run:
            import firebase_admin
            from firebase_admin import credentials, messaging

            if not firebase_admin._apps:
                firebase_admin.initialize_app(credentials.Certificate(credentials_path))
            self._messaging = messaging

    def send(self, o: Outage) -> list[dict]:
        sent = []
        for muni in dict.fromkeys(o.municipalities()):
            msg = message_for(o, muni)
            if self.dry_run:
                print(f"[dry-run] -> {msg['topic']}: {msg['title']} | {msg['body']}")
            else:
                m = self._messaging
                m.send(m.Message(
                    topic=msg["topic"],
                    notification=m.Notification(title=msg["title"], body=msg["body"]),
                    data=msg["data"],
                    android=m.AndroidConfig(priority="high"),
                ))
            sent.append(msg)
        return sent
