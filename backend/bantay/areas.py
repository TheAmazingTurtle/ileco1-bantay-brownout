"""Municipalities in ILECO I's franchise area.

Edit this list if it is incomplete; topic names are derived from it, so the
app and the backend must use the same spelling.
"""

from __future__ import annotations

from .text import key

MUNICIPALITIES = [
    "Alimodian",
    "Guimbal",
    "Igbaras",
    "Leon",
    "Maasin",
    "Miagao",
    "Oton",
    "San Joaquin",
    "San Miguel",
    "Tigbauan",
    "Tubungan",
]

_BY_KEY = {key(m): m for m in MUNICIPALITIES}
# Common alternative spellings
_BY_KEY[key("Miag-ao")] = "Miagao"


def canonical(name: str) -> str | None:
    """Map a name as written in a post to the canonical municipality, if known."""
    return _BY_KEY.get(key(name))


def topic(municipality: str) -> str:
    """FCM topic for a municipality, e.g. 'ileco1_san_joaquin'."""
    return "ileco1_" + municipality.lower().replace(" ", "_")


def mentioned(text: str) -> list[str]:
    """Municipalities whose names appear anywhere in the text (fallback)."""
    flat = key(text)
    return [m for m in MUNICIPALITIES if key(m) in flat]
