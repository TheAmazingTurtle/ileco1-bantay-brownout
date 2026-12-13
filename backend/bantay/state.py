"""Remembers which posts were already handled, in a small JSON file."""

from __future__ import annotations

import json
from pathlib import Path


class State:
    def __init__(self, path: str | Path):
        self.path = Path(path)
        data = json.loads(self.path.read_text()) if self.path.exists() else {}
        self.seen: dict[str, str] = data.get("seen", {})       # post id -> posted_at
        self.outages: list[dict] = data.get("outages", [])      # recent parsed notices
        self.first_run = not self.path.exists()

    def is_new(self, post_id: str) -> bool:
        return post_id not in self.seen

    def mark(self, post_id: str, posted_at: str | None) -> None:
        self.seen[post_id] = posted_at or ""

    def add_outage(self, outage: dict, keep: int = 100) -> None:
        self.outages = ([outage] + [o for o in self.outages if o["post_id"] != outage["post_id"]])[:keep]

    def save(self) -> None:
        # Keep the seen list bounded; the feed only ever shows 5 posts.
        if len(self.seen) > 500:
            self.seen = dict(sorted(self.seen.items(), key=lambda kv: kv[1])[-500:])
        self.path.parent.mkdir(parents=True, exist_ok=True)
        tmp = self.path.with_suffix(".tmp")
        tmp.write_text(json.dumps({"seen": self.seen, "outages": self.outages}, indent=2, ensure_ascii=False))
        tmp.replace(self.path)
