import json

import pytest

from bantay.notify import MAX_DATA_BYTES, Notifier, _data_size, message_for
from bantay.outage import Area, Barangay, Outage


def outage(areas):
    return Outage(
        post_id="abc", kind="scheduled", title="NOTICE OF SCHEDULED POWER INTERRUPTION",
        dates=["2026-12-12"], start="2026-12-12T06:00:00+08:00", end="2026-12-12T12:00:00+08:00",
        reason="Line maintenance.", areas=areas, posted_at="2026-12-10T09:00:00+08:00",
        url="https://www.facebook.com/example",
    )


def test_message_carries_title_body_and_only_that_towns_area():
    o = outage([Area("Guimbal", "whole_except", [Barangay("Igocolo")]),
                Area("Tigbauan", "portion", [Barangay("Supa", True)])])
    msg = message_for(o, "Tigbauan")
    assert msg["topic"] == "ileco1_tigbauan"
    data = msg["data"]
    assert all(isinstance(v, str) for v in data.values())
    assert data["title"] == msg["title"] == "Scheduled interruption: Tigbauan"
    assert data["body"] == msg["body"]
    assert data["municipality"] == "Tigbauan"
    sent = json.loads(data["outage"])
    assert sent["areas"] == [{"municipality": "Tigbauan", "scope": "portion",
                              "barangays": [{"name": "Supa", "portion": True}]}]
    assert "truncated" not in sent


def test_long_barangay_list_is_dropped_to_fit_fcm_limit():
    many = [Barangay(f"Barangay Number {i}") for i in range(300)]
    msg = message_for(outage([Area("Miagao", "whole_except", many)]), "Miagao")
    assert _data_size(msg["data"]) <= MAX_DATA_BYTES
    sent = json.loads(msg["data"]["outage"])
    assert sent["truncated"] is True
    assert sent["areas"] == [{"municipality": "Miagao", "scope": "whole_except", "barangays": []}]


def test_android_gets_data_only_and_ios_gets_an_alert(monkeypatch):
    messaging = pytest.importorskip("firebase_admin.messaging")
    sent = []
    monkeypatch.setattr(messaging, "send", lambda m: sent.append(m))
    n = Notifier()
    n.dry_run, n._messaging = False, messaging
    n.send(outage([Area("Oton", "whole")]))
    (m,) = sent
    assert m.topic == "ileco1_oton"
    assert m.notification is None  # otherwise Android shows it without asking the app
    assert m.android.priority == "high"
    assert m.data["title"] == "Scheduled interruption: Oton"
    assert m.apns.payload.aps.alert.title == "Scheduled interruption: Oton"


def test_push_matches_the_apps_fixture():
    """app/test/push_test.dart reads this same file. If the message format
    changes on purpose, regenerate the fixture and update the app."""
    from pathlib import Path

    fixtures = Path(__file__).resolve().parents[2] / "app" / "test" / "fixtures"
    d = json.loads((fixtures / "outages_2026-12-13.json").read_text(encoding="utf-8"))["outages"][0]
    o = Outage(**{**d, "areas": [Area(a["municipality"], a["scope"], [Barangay(**b) for b in a["barangays"]])
                                 for a in d["areas"]]})
    expected = json.loads((fixtures / "push_data_2026-12-12.json").read_text(encoding="utf-8"))
    for muni, data in expected.items():
        assert message_for(o, muni)["data"] == data
