from datetime import datetime
from pathlib import Path

from bantay import scrape
from bantay.outage import Post, classify, extract, parse_areas, parse_window
from bantay.text import normalize

FIXTURE = Path(__file__).parent / "fixtures" / "feed_2026-12-10.html"


def posts():
    return scrape.parse_feed(FIXTURE.read_text(encoding="utf-8"))


def test_reads_all_five_posts_with_times():
    ps = posts()
    assert len(ps) == 5
    assert ps[0].posted_at == datetime(2026, 12, 10, 9, 30, tzinfo=scrape.MANILA)
    assert ps[4].posted_at == datetime(2026, 12, 9, 21, 6, tzinfo=scrape.MANILA)
    assert len({p.id for p in ps}) == 5


def test_only_the_notice_is_an_outage():
    kinds = [classify(p.text) for p in posts()]
    assert kinds == [None, "scheduled", None, None, None]


def test_bold_and_lookalike_letters_are_normalized():
    assert normalize("𝗡𝗢𝗧𝗜𝗖𝗘 🗓️ IGOCOLО") == "NOTICE IGOCOLO"


def test_dec12_notice():
    o = extract(posts()[1])
    assert o.kind == "scheduled"
    assert o.dates == ["2026-12-12"]
    assert o.start == "2026-12-12T06:00:00+08:00"
    assert o.end == "2026-12-12T12:00:00+08:00"
    assert o.reason.startswith("To conduct relocation of double-circuit backbone pole")
    assert o.municipalities() == ["Guimbal", "Igbaras", "Tigbauan"]
    g, i, t = o.areas
    assert g.scope == "whole_except" and len(g.barangays) == 8
    assert "Igocolo" in [b.name for b in g.barangays]
    assert i.scope == "whole_except" and len(i.barangays) == 17
    assert i.barangays[-1].name == "Taytay"
    assert t.scope == "portion"
    assert [(b.name, b.portion) for b in t.barangays] == [
        ("Buyu-An", False), ("Parara Sur", True), ("Supa", True)]


def test_closing_sentence_does_not_make_a_notice():
    text = "THANK YOU MCOs\nGreat turnout today.\nWe apologize for any scheduled power interruption delays."
    assert classify(text) is None


def test_other_kinds():
    assert classify("EMERGENCY POWER INTERRUPTION\nDECEMBER 3") == "emergency"
    assert classify("NOTICE OF UNSCHEDULED POWER INTERRUPTION") == "unscheduled"
    assert classify("CANCELLED: SCHEDULED POWER INTERRUPTION") == "cancelled"
    assert classify("POWER RESTORED\nMiagao feeder") == "restored"


def test_time_windows():
    from datetime import date
    d = date(2026, 12, 15)
    s, e = parse_window("8:00 A.M. - 3:00 P.M. (7 HOURS)", d)
    assert (s.hour, e.hour) == (8, 15)
    s, e = parse_window("1:00 - 5:00 PM", d)
    assert (s.hour, e.hour) == (13, 17)
    s, e = parse_window("9:00 AM - 12:00 NN", d)
    assert (s.hour, e.hour) == (9, 12)
    s, e = parse_window("10:00 PM - 2:00 AM", d)
    assert e.day == 16 and e.hour == 2


def test_fallback_to_mentioned_towns():
    areas = parse_areas("AFFECTED AREAS:\nSome barangays in Miag-ao and San Joaquin")
    assert [a.municipality for a in areas] == ["Miagao", "San Joaquin"]


def test_cli_first_run_is_silent_then_alerts(tmp_path, capsys):
    from bantay.__main__ import main
    state, export = tmp_path / "state.json", tmp_path / "outages.json"
    common = ["--html", str(FIXTURE), "--state", str(state), "--export", str(export), "--stale-hours", "100000"]
    assert main(common) == 0
    assert "[dry-run]" not in capsys.readouterr().out
    assert export.exists()
    # Second run: nothing new, nothing sent.
    assert main(common) == 0
    assert "[dry-run]" not in capsys.readouterr().out
