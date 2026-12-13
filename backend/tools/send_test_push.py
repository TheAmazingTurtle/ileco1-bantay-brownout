"""Send a made-up notice to debug builds of the app, to test alerts.

It goes to the topic "ileco1_test", which only debug builds subscribe to
(`flutter run`), so real users never get it. The message has the same format
as a real one; the app decides from your barangay whether to show an alert,
and always adds it to the Alerts tab. Follow --town in the app first.

    cd backend
    python tools/send_test_push.py --credentials service-account.json \\
        --town Tigbauan --scope portion --barangay "Parara Sur"
    python tools/send_test_push.py ... --scope whole_except --barangay Nanga   # Guimbal
    python tools/send_test_push.py ... --scope whole

Leave out --credentials to print the message instead (dry run).
"""

from __future__ import annotations

import argparse
import sys
from datetime import datetime, timedelta
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from bantay.areas import MUNICIPALITIES  # noqa: E402
from bantay.notify import Notifier, message_for  # noqa: E402
from bantay.outage import Area, Barangay, Outage  # noqa: E402
from bantay.scrape import MANILA  # noqa: E402

TEST_TOPIC = "ileco1_test"


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--credentials", help="Firebase service-account JSON; omit for a dry run")
    p.add_argument("--town", default="Tigbauan", choices=MUNICIPALITIES)
    p.add_argument("--scope", default="portion", choices=["whole", "whole_except", "portion", "listed"])
    p.add_argument("--barangay", action="append", default=[], help="repeat for more; prefix with ~ for 'portion of'")
    p.add_argument("--kind", default="scheduled",
                   choices=["scheduled", "unscheduled", "emergency", "restored", "cancelled", "rescheduled"])
    args = p.parse_args()

    start = (datetime.now(MANILA) + timedelta(days=1)).replace(hour=8, minute=0, second=0, microsecond=0)
    outage = Outage(
        post_id=f"test-{datetime.now(MANILA):%Y%m%d%H%M%S}",
        kind=args.kind,
        title="TEST NOTICE (not real)",
        dates=[start.date().isoformat()],
        start=start.isoformat(),
        end=(start + timedelta(hours=4)).isoformat(),
        reason="Test sent with backend/tools/send_test_push.py. This is not a real ILECO I notice.",
        areas=[Area(args.town, args.scope,
                    [Barangay(b.lstrip("~"), b.startswith("~")) for b in args.barangay])],
        posted_at=datetime.now(MANILA).isoformat(),
        url=None,
    )
    msg = {**message_for(outage, args.town), "topic": TEST_TOPIC}
    msg["title"] = "[TEST] " + msg["title"]
    msg["data"]["title"] = msg["title"]
    Notifier(args.credentials).deliver(msg)
    print(f"sent to {TEST_TOPIC}: {msg['title']} | {msg['body']}" if args.credentials else "(dry run)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
