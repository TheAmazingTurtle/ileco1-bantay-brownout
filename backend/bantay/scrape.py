"""Fetch ileco1.com and read the posts in its "Official Facebook Page" feed.

The site embeds the feed with the Feed Them Social WordPress plugin, which
renders each post as `div.fts-jal-single-fb-post` with:
  span.fts-jal-fb-post-time   e.g. "Thursday, December 10th, 2026 at 9:00am"
  div.fts-jal-fb-message      post text, lines separated by <br>
  a.fts-view-on-facebook-url  link to the post on Facebook
Only the 5 newest posts are shown, so poll often.
"""

from __future__ import annotations

import hashlib
import re
from dataclasses import dataclass
from datetime import datetime
from zoneinfo import ZoneInfo

import requests
from bs4 import BeautifulSoup

from .text import normalize

URL = "https://ileco1.com/"
MANILA = ZoneInfo("Asia/Manila")
USER_AGENT = "ileco1-bantay-brownout/0.1 (outage alert app; contact via GitHub)"

_TIME_RE = re.compile(
    r"(?P<month>[A-Za-z]+)\s+(?P<day>\d{1,2})(?:st|nd|rd|th)?,\s*(?P<year>\d{4})"
    r"\s+at\s+(?P<hour>\d{1,2}):(?P<minute>\d{2})\s*(?P<ampm>am|pm)",
    re.IGNORECASE,
)


@dataclass
class Post:
    id: str
    posted_at: datetime | None
    text: str          # normalized text
    raw_text: str      # text as shown on the site
    url: str | None


def fetch(url: str = URL, timeout: float = 30) -> str:
    resp = requests.get(url, headers={"User-Agent": USER_AGENT}, timeout=timeout)
    resp.raise_for_status()
    return resp.text


def parse_post_time(s: str) -> datetime | None:
    m = _TIME_RE.search(s or "")
    if not m:
        return None
    hour = int(m["hour"]) % 12 + (12 if m["ampm"].lower() == "pm" else 0)
    try:
        return datetime.strptime(
            f"{m['month']} {m['day']} {m['year']} {hour}:{m['minute']}", "%B %d %Y %H:%M"
        ).replace(tzinfo=MANILA)
    except ValueError:
        return None


def _message_text(el) -> str:
    for br in el.find_all("br"):
        br.replace_with("\n")
    return el.get_text()


def parse_feed(html: str) -> list[Post]:
    soup = BeautifulSoup(html, "html.parser")
    posts = []
    for el in soup.select("div.fts-jal-single-fb-post"):
        time_el = el.select_one(".fts-jal-fb-post-time")
        msg_el = el.select_one(".fts-jal-fb-message")
        link_el = el.select_one("a.fts-view-on-facebook-url") or el.select_one("a.fts-jal-fb-see-more")
        raw = _message_text(msg_el) if msg_el else ""
        text = normalize(raw)
        time_str = time_el.get_text(" ", strip=True) if time_el else ""
        # The Facebook link is not always a stable per-post URL (single-photo
        # posts link to photo.php), so the ID is a hash of time + text start.
        pid = hashlib.sha1(f"{time_str}|{text[:300]}".encode()).hexdigest()[:16]
        posts.append(Post(
            id=pid,
            posted_at=parse_post_time(time_str),
            text=text,
            raw_text=raw.strip(),
            url=link_el.get("href") if link_el else None,
        ))
    return posts
