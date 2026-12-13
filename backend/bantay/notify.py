"""Push notifications through Firebase Cloud Messaging topics.

The app subscribes each user to the topic of their municipality
(see areas.topic), e.g. "ileco1_miagao". The full notice, including the
barangay lists, goes in the data payload so the app can tell a user in an
excepted barangay that they are not affected.

Android gets a data-only message (title and body are in `data`): a message
with a `notification` block is shown by Android itself while the app is in
the background, so the app could not hold back alerts for barangays that are
not affected. iOS gets an APNs alert instead, because iOS does not reliably
wake an app for data-only pushes; there every subscriber sees the alert.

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


# FCM rejects messages whose data payload is over 4096 bytes.
MAX_DATA_BYTES = 3800


def _data_size(data: dict) -> int:
    return sum(len(k.encode()) + len(v.encode()) for k, v in data.items())


def message_for(o: Outage, municipality: str) -> dict:
    area = next(a for a in o.areas if a.municipality == municipality)
    scope = {
        "whole": "whole town",
        "whole_except": f"whole town except {len(area.barangays)} barangays",
        "portion": f"parts: {', '.join(b.name for b in area.barangays[:4])}" + ("..." if len(area.barangays) > 4 else ""),
        "listed": "see details",
    }[area.scope]
    title = f"{KIND_LABEL.get(o.kind, 'Advisory')}: {municipality}"
    body = " | ".join(x for x in (_when(o), scope) if x)
    # Only this town's area goes in, to stay under FCM's 4 KB data limit.
    outage = {**o.to_dict(), "areas": [asdict(area)]}
    # FCM data values must be strings.
    data = {"title": title, "body": body, "municipality": municipality,
            "outage": json.dumps(outage, ensure_ascii=False)}
    if _data_size(data) > MAX_DATA_BYTES:
        # Very long barangay list: send the notice without it. The app treats
        # "truncated" as "may be affected" and shows the full list from
        # outages.json.
        outage["areas"] = [{**asdict(area), "barangays": []}]
        outage["truncated"] = True
        data["outage"] = json.dumps(outage, ensure_ascii=False)
    return {"topic": topic(municipality), "title": title, "body": body, "data": data}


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
            self.deliver(msg)
            sent.append(msg)
        return sent

    def deliver(self, msg: dict) -> None:
        """Send one message built by message_for."""
        if self.dry_run:
            print(f"[dry-run] -> {msg['topic']}: {msg['title']} | {msg['body']}")
        else:
            m = self._messaging
            m.send(m.Message(
                topic=msg["topic"],
                data=msg["data"],
                # No top-level notification: the Android app decides
                # whether to show one, from the user's barangay.
                android=m.AndroidConfig(priority="high"),
                apns=m.APNSConfig(
                    headers={"apns-priority": "10"},
                    payload=m.APNSPayload(aps=m.Aps(
                        alert=m.ApsAlert(title=msg["title"], body=msg["body"]),
                        sound="default",
                    )),
                ),
            ))
