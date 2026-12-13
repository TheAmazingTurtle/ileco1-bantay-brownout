"""Check ileco1.com for new outage notices and send alerts.

    python -m bantay                  # check once (dry run)
    python -m bantay --loop 900       # check every 15 minutes
    python -m bantay --html page.html # use a saved page instead of fetching
    python -m bantay --fcm-credentials service-account.json   # really send
"""

from __future__ import annotations

import argparse
import json
import logging
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path

from . import scrape
from .notify import Notifier
from .outage import extract
from .state import State

log = logging.getLogger("bantay")


def check_once(args, notifier: Notifier) -> int:
    html = Path(args.html).read_text(encoding="utf-8") if args.html else scrape.fetch(args.url)
    posts = scrape.parse_feed(html)
    if not posts:
        log.error("No feed posts found. The site layout or plugin may have changed.")
        return 2

    newest = max((p.posted_at for p in posts if p.posted_at), default=None)
    now = datetime.now(scrape.MANILA)
    if newest is None:
        log.warning("Could not read any post times.")
    elif now - newest > timedelta(hours=args.stale_hours):
        log.warning("Feed looks stale: newest post is from %s (%.0f hours ago). "
                    "ileco1.com may not be refreshing its Facebook feed.",
                    newest.strftime("%b %d %I:%M %p"), (now - newest).total_seconds() / 3600)

    state = State(args.state)
    silent = state.first_run and not args.notify_existing
    if silent:
        log.info("First run: recording current posts without sending alerts.")

    new_count = 0
    for post in sorted(posts, key=lambda p: p.posted_at or now):
        if not state.is_new(post.id):
            continue
        new_count += 1
        outage = extract(post)
        state.mark(post.id, post.posted_at.isoformat() if post.posted_at else None)
        if outage is None:
            log.info("New post (not an outage notice): %s", post.text.splitlines()[0][:70] if post.text else "")
            continue
        state.add_outage(outage.to_dict())
        log.info("Outage notice: %s %s -> %s", outage.kind, outage.start or outage.dates, outage.municipalities())
        if not outage.areas:
            log.warning("Could not tell which areas are affected; not sending.")
            continue
        ended = outage.end and datetime.fromisoformat(outage.end) < now
        if silent or ended:
            continue
        notifier.send(outage)

    state.save()
    if args.export:
        Path(args.export).write_text(json.dumps(
            {"updated": now.isoformat(), "newest_post": newest.isoformat() if newest else None,
             "outages": state.outages}, indent=2, ensure_ascii=False), encoding="utf-8")
    log.info("Checked %d posts, %d new.", len(posts), new_count)
    return 0


def main(argv=None) -> int:
    p = argparse.ArgumentParser(prog="bantay", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--url", default=scrape.URL)
    p.add_argument("--html", help="read this saved HTML file instead of fetching")
    p.add_argument("--state", default="data/state.json")
    p.add_argument("--export", default="data/outages.json", help="JSON file of recent notices for the app ('' to skip)")
    p.add_argument("--fcm-credentials", help="Firebase service-account JSON; omit for dry run")
    p.add_argument("--loop", type=int, metavar="SECONDS", help="keep checking at this interval")
    p.add_argument("--stale-hours", type=float, default=24)
    p.add_argument("--notify-existing", action="store_true", help="on first run, alert for posts already on the page")
    p.add_argument("-v", "--verbose", action="store_true")
    args = p.parse_args(argv)

    logging.basicConfig(level=logging.DEBUG if args.verbose else logging.INFO,
                        format="%(asctime)s %(levelname)s %(message)s")
    if args.export:
        Path(args.export).parent.mkdir(parents=True, exist_ok=True)
    notifier = Notifier(args.fcm_credentials)

    if not args.loop:
        return check_once(args, notifier)
    while True:
        try:
            check_once(args, notifier)
        except Exception:
            log.exception("Check failed; will retry.")
        time.sleep(args.loop)


if __name__ == "__main__":
    sys.exit(main())
