"""Write app/assets/areas.json: the towns in bantay/areas.py with their
barangays from the PSGC (Philippine Standard Geographic Code).

PSA's own site (psa.gov.ph/classification/psgc) does not allow automated
downloads, so this reads the PSGC API at psgc.gitlab.io, which republishes
PSA's data. When it was first run (2026-12-13) its codes and names matched
psgc.cloud for every barangay in these towns.

    cd backend
    python tools/build_app_areas.py            # fetch and write
    python tools/build_app_areas.py --check    # fail if the file is out of date

Run it after editing bantay/areas.py.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from datetime import date
from pathlib import Path

import requests

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from bantay.areas import MUNICIPALITIES, topic  # noqa: E402
from bantay.text import key  # noqa: E402

API = "https://psgc.gitlab.io/api"
ILOILO = "063000000"
OUT = Path(__file__).resolve().parents[2] / "app" / "assets" / "areas.json"


def get(path: str):
    r = requests.get(f"{API}/{path}", timeout=30, headers={"User-Agent": "ileco1-bantay-brownout"})
    r.raise_for_status()
    return r.json()


def natural(name: str) -> list:
    """Sort key that puts "Bgy. 2" before "Bgy. 10"."""
    return [int(x) if x.isdigit() else x.lower() for x in re.split(r"(\d+)", name)]


def aliases(b: dict) -> list[str]:
    """Former names, which notices may still use. A former name that is a
    town name (Sapa, Miagao was once "Miagao") would match the wrong place."""
    old = (b.get("oldName") or "").strip()
    return [old] if old and key(old) not in {key(m) for m in MUNICIPALITIES} else []


def build() -> dict:
    towns = {key(t["name"]): t for t in get(f"provinces/{ILOILO}/cities-municipalities/")}
    out = []
    for name in MUNICIPALITIES:
        t = towns.get(key(name))
        if t is None:
            raise SystemExit(f"{name!r} (bantay/areas.py) is not a PSGC town in Iloilo")
        brgys = get(f"cities-municipalities/{t['code']}/barangays/")
        out.append({
            "name": name,
            "topic": topic(name),
            "psgc": t["psgc10DigitCode"] if "psgc10DigitCode" in t else t["code"],
            "barangays": [
                {"name": b["name"].strip(), "psgc": b.get("psgc10DigitCode") or b["code"],
                 **({"aliases": aliases(b)} if aliases(b) else {})}
                for b in sorted(brgys, key=lambda b: natural(b["name"]))
            ],
        })
    return {
        "source": "PSGC (Philippine Statistics Authority), via psgc.gitlab.io",
        "fetched": date.today().isoformat(),
        "municipalities": out,
    }


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--check", action="store_true", help="compare with the existing file instead of writing")
    args = p.parse_args()
    data = build()
    if args.check:
        old = json.loads(OUT.read_text(encoding="utf-8"))
        if old["municipalities"] != data["municipalities"]:
            print(f"{OUT} is out of date; run without --check", file=sys.stderr)
            return 1
        print("up to date")
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(data, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    n = sum(len(m["barangays"]) for m in data["municipalities"])
    print(f"wrote {OUT}: {len(data['municipalities'])} towns, {n} barangays")
    return 0


if __name__ == "__main__":
    sys.exit(main())
