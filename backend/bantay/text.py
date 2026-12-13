"""Text clean-up for ILECO I Facebook posts.

The posts use "mathematical bold" Unicode letters for headings (𝗡𝗢𝗧𝗜𝗖𝗘),
emoji, and sometimes look-alike letters from other alphabets (a Cyrillic "О"
was found in "IGOCOLО"). NFKC folds the bold letters back to ASCII; the
homoglyph table handles the rest.
"""

from __future__ import annotations

import re
import unicodedata

# Cyrillic and Greek letters that look identical to Latin ones.
_HOMOGLYPHS = str.maketrans({
    "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O",
    "Р": "P", "С": "C", "Т": "T", "Х": "X", "У": "Y", "І": "I", "Ј": "J",
    "а": "a", "е": "e", "о": "o", "р": "p", "с": "c", "х": "x", "у": "y",
    "і": "i", "ј": "j",
    "Α": "A", "Β": "B", "Ε": "E", "Ζ": "Z", "Η": "H", "Ι": "I", "Κ": "K",
    "Μ": "M", "Ν": "N", "Ο": "O", "Ρ": "P", "Τ": "T", "Υ": "Y", "Χ": "X",
    "ο": "o",
    # Dashes and quotes
    "–": "-", "—": "-", "‒": "-", "−": "-",
    "‘": "'", "’": "'", "“": '"', "”": '"',
})

# Emoji and pictographs, variation selectors, zero-width joiners.
_EMOJI = re.compile(
    "[\U0001F000-\U0001FAFF☀-➿⬀-⯿️︎‍⃣]"
)


def normalize(text: str) -> str:
    """Return plain ASCII-ish text with line breaks kept."""
    text = unicodedata.normalize("NFKC", text)
    text = text.translate(_HOMOGLYPHS)
    text = _EMOJI.sub("", text)
    lines = [re.sub(r"[ \t ]+", " ", ln).strip() for ln in text.splitlines()]
    return "\n".join(lines).strip()


def key(name: str) -> str:
    """Comparison key for place names: upper case, letters and digits only."""
    return re.sub(r"[^A-Z0-9]", "", normalize(name).upper())
