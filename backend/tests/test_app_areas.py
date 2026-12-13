"""The app's bundled town list must match bantay/areas.py (the source of
truth), or the app would subscribe to topics the backend never sends to."""

import json
from pathlib import Path

from bantay.areas import MUNICIPALITIES, topic

APP_AREAS = Path(__file__).resolve().parents[2] / "app" / "assets" / "areas.json"


def test_app_towns_and_topics_match_backend():
    data = json.loads(APP_AREAS.read_text(encoding="utf-8"))
    towns = data["municipalities"]
    assert [m["name"] for m in towns] == MUNICIPALITIES, "run backend/tools/build_app_areas.py"
    assert [m["topic"] for m in towns] == [topic(m) for m in MUNICIPALITIES]
    for m in towns:
        assert m["barangays"], m["name"]
        assert len({b["psgc"] for b in m["barangays"]}) == len(m["barangays"])
