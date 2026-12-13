"""Recognise outage notices and pull out when and where.

Format seen on ileco1.com (Dec 2026), after normalisation:

    NOTICE OF SCHEDULED POWER INTERRUPTION
    DECEMBER 12, 2026 (SATURDAY)
    6:00 A.M. - 12:00 P.M. (6 HOURS)
    REASON:
    To conduct relocation of ...
    AFFECTED AREAS:
    A. WHOLE MUNICIPALITY OF GUIMBAL, EXCEPT:
    1. BACONG
    ...
    C. PORTION OF TIGBAUAN
    1. BUYU-AN
    2. PORTION OF PARARA SUR
"""

from __future__ import annotations

import re
from dataclasses import asdict, dataclass, field
from datetime import date, datetime, time

from . import areas as areas_mod
from .scrape import MANILA, Post

# Checked in order; the first match wins. Only the first few lines of a post
# are searched so that a closing sentence like "this scheduled power
# interruption may cause" does not turn an unrelated post into a notice.
KINDS = [
    ("cancelled", re.compile(r"\b(CANCELL?ED|POSTPONED)\b.*\bINTERRUPTION|\bINTERRUPTION\b.*\b(CANCELL?ED|POSTPONED)\b")),
    ("rescheduled", re.compile(r"\bRESCHEDULED\b")),
    ("restored", re.compile(r"\b(POWER\s+)?(RESTORED|RESTORATION)\b")),
    ("emergency", re.compile(r"\bEMERGENCY\s+(POWER\s+)?INTERRUPTION\b")),
    ("unscheduled", re.compile(r"\bUNSCHEDULED\s+(POWER\s+)?INTERRUPTION\b|\bPOWER\s+OUTAGE\b|\bLINE\s+TRIP")),
    ("scheduled", re.compile(r"\bSCHEDULED\s+(POWER\s+)?INTERRUPTION\b")),
]
HEADLINE_LINES = 3

MONTHS = "JANUARY|FEBRUARY|MARCH|APRIL|MAY|JUNE|JULY|AUGUST|SEPTEMBER|OCTOBER|NOVEMBER|DECEMBER"
_DATE_RE = re.compile(rf"\b({MONTHS})\s+(\d{{1,2}})(?:\s*,\s*(\d{{4}}))?", re.IGNORECASE)
_CLOCK = r"(\d{1,2})(?::(\d{2}))?\s*(A\.?\s*M\.?|P\.?\s*M\.?|NN|NOON|MN)?"
_RANGE_RE = re.compile(rf"{_CLOCK}\s*(?:-|TO)\s*{_CLOCK}", re.IGNORECASE)

_SECTION_RE = re.compile(
    r"^(?:[A-Z]\.|[IVX]+\.)?\s*"
    r"(?P<scope>WHOLE|ENTIRE|PORTIONS?|PARTS?)\s+(?:OF\s+)?(?:THE\s+)?"
    r"(?:MUNICIPALITY\s+OF\s+|TOWN\s+OF\s+)?(?P<name>[A-Z][A-Z .'-]*?)"
    r"(?:\s*,?\s*(?P<except>EXCEPT(?:\s+THE\s+FOLLOWING)?))?\s*:?\s*$",
    re.IGNORECASE,
)
_ITEM_RE = re.compile(r"^\d+[.)]\s*(?P<name>.+?)\s*$")
_PORTION_PREFIX = re.compile(r"^(PORTIONS?|PARTS?)\s+OF\s+", re.IGNORECASE)


@dataclass
class Barangay:
    name: str
    portion: bool = False


@dataclass
class Area:
    municipality: str
    scope: str  # "whole", "whole_except", "portion", "listed"
    barangays: list[Barangay] = field(default_factory=list)


@dataclass
class Outage:
    post_id: str
    kind: str
    title: str
    dates: list[str]                 # ISO dates mentioned
    start: str | None                # ISO datetime, Manila time
    end: str | None
    reason: str | None
    areas: list[Area]
    posted_at: str | None
    url: str | None

    def municipalities(self) -> list[str]:
        return [a.municipality for a in self.areas]

    def to_dict(self) -> dict:
        return asdict(self)


def classify(text: str) -> str | None:
    """Kind of notice, judged from short heading-like lines at the top."""
    lines = [ln for ln in text.upper().splitlines() if ln.strip()][:HEADLINE_LINES]
    head = " ".join(ln for ln in lines if len(ln.split()) <= 6)
    for kind, rx in KINDS:
        if rx.search(head):
            return kind
    return None


def _year_for(month_day: tuple[int, int], posted: datetime | None) -> int:
    ref = posted or datetime.now(MANILA)
    # A notice posted in December about "JANUARY 3" means next year.
    if month_day[0] < ref.month - 6:
        return ref.year + 1
    return ref.year


def parse_dates(text: str, posted: datetime | None) -> list[date]:
    out: list[date] = []
    for m in _DATE_RE.finditer(text):
        month = datetime.strptime(m[1].title(), "%B").month
        day = int(m[2])
        year = int(m[3]) if m[3] else _year_for((month, day), posted)
        try:
            d = date(year, month, day)
        except ValueError:
            continue
        if d not in out:
            out.append(d)
    return out


def _to_time(h: str, mnt: str | None, suffix: str | None, fallback_pm: bool | None) -> time:
    hour, minute = int(h), int(mnt or 0)
    s = (suffix or "").upper().replace(".", "").replace(" ", "")
    if s in ("NN", "NOON"):
        return time(12, minute)
    if s == "MN":
        return time(0, minute)
    pm = s == "PM" if s else bool(fallback_pm)
    hour = hour % 12 + (12 if pm else 0)
    return time(hour, minute)


def parse_window(text: str, day: date | None) -> tuple[datetime | None, datetime | None]:
    if day is None:
        return None, None
    for line in text.splitlines():
        m = _RANGE_RE.search(line)
        # Require at least one AM/PM marker so dates like "12, 2026" don't match.
        if not m or not (m[3] or m[6]):
            continue
        end_t = _to_time(m[4], m[5], m[6], None)
        # "1:00 - 5:00 PM": an unmarked start shares the end's half of the day
        # when that keeps it before the end.
        start_pm = None
        if not m[3]:
            start_pm = end_t.hour >= 12 and int(m[1]) % 12 + 12 <= end_t.hour
        start_t = _to_time(m[1], m[2], m[3], start_pm)
        start = datetime.combine(day, start_t, MANILA)
        end = datetime.combine(day, end_t, MANILA)
        if end <= start:  # runs past midnight
            end = datetime.combine(date.fromordinal(day.toordinal() + 1), end_t, MANILA)
        return start, end
    return None, None


def parse_reason(text: str) -> str | None:
    m = re.search(r"REASON\s*:?\s*\n?(.+?)(?:\n\s*\n|\nAFFECTED|$)", text, re.IGNORECASE | re.DOTALL)
    return " ".join(m[1].split()) if m else None


def parse_areas(text: str) -> list[Area]:
    lines = text.splitlines()
    start = next((i for i, ln in enumerate(lines) if re.search(r"AFFECTED\s+AREAS?", ln, re.I)), None)
    body = lines[start + 1:] if start is not None else lines
    result: list[Area] = []
    current: Area | None = None
    for ln in body:
        ln = ln.strip()
        if not ln:
            continue
        sec = _SECTION_RE.match(ln)
        muni = areas_mod.canonical(sec["name"]) if sec else None
        if sec and muni:
            scope = sec["scope"].upper()
            if scope.startswith(("WHOLE", "ENTIRE")):
                scope = "whole_except" if sec["except"] else "whole"
            else:
                scope = "portion"
            current = Area(muni, scope)
            result.append(current)
            continue
        bare = areas_mod.canonical(re.sub(r"^[A-Z]\.\s*|:$", "", ln))
        if bare and not _ITEM_RE.match(ln):
            current = Area(bare, "listed")
            result.append(current)
            continue
        item = _ITEM_RE.match(ln)
        if item and current is not None:
            name = item["name"]
            portion = bool(_PORTION_PREFIX.match(name))
            name = _PORTION_PREFIX.sub("", name).strip()
            current.barangays.append(Barangay(name.title(), portion))
            continue
        if current is not None and not item:
            # Closing sentences ("We apologize ...") end the list.
            if len(ln.split()) > 6:
                break
    if not result:
        result = [Area(m, "listed") for m in areas_mod.mentioned(text)]
    return result


def extract(post: Post) -> Outage | None:
    kind = classify(post.text)
    if kind is None:
        return None
    dates = parse_dates(post.text, post.posted_at)
    start, end = parse_window(post.text, dates[0] if dates else None)
    first = next((ln for ln in post.text.splitlines() if ln.strip()), "")
    return Outage(
        post_id=post.id,
        kind=kind,
        title=first.strip(),
        dates=[d.isoformat() for d in dates],
        start=start.isoformat() if start else None,
        end=end.isoformat() if end else None,
        reason=parse_reason(post.text),
        areas=parse_areas(post.text),
        posted_at=post.posted_at.isoformat() if post.posted_at else None,
        url=post.url,
    )
