"""Rebuild feed_2026-12-10.html: the ileco1.com Facebook feed as captured on
2026-12-13 (newest post Dec 10). The markup copies the Feed Them Social plugin
structure; the outage post text is verbatim, including its "mathematical bold"
letters and the Cyrillic O in "IGOCOLО". Image tags are left out.
"""

from html import escape
from pathlib import Path


def bold(s: str) -> str:
    out = []
    for ch in s:
        if "A" <= ch <= "Z":
            out.append(chr(0x1D5D4 + ord(ch) - ord("A")))
        elif "a" <= ch <= "z":
            out.append(chr(0x1D5EE + ord(ch) - ord("a")))
        elif "0" <= ch <= "9":
            out.append(chr(0x1D7EC + ord(ch) - ord("0")))
        else:
            out.append(ch)
    return "".join(out)


OUTAGE = "\n".join([
    bold("NOTICE OF SCHEDULED POWER INTERRUPTION"),
    "🗓️ " + bold("DECEMBER 12, 2026 (SATURDAY)"),
    "🕕 " + bold("6:00 A.M.") + " – " + bold("12:00 P.M. (6 HOURS)"),
    "",
    "🚧 " + bold("REASON:"),
    "To conduct relocation of double-circuit backbone pole obstructing private property at Balantad, Guimbal, and parallel clearing of lines.",
    "",
    "📍 " + bold("AFFECTED AREAS:"),
    "",
    bold("A. WHOLE MUNICIPALITY OF GUIMBAL, EXCEPT:"),
    "1. BACONG", "2. BINANUA-AN", "3. BONGOL SAN MIGUEL", "4. BULUNGAN", "5. CAMANGAHAN",
    "6. IGOCOLО", "7. NAHAPAY", "8. SIPITAN BADIANG",
    "",
    bold("B. WHOLE MUNICIPALITY OF IGBARAS, EXCEPT:"),
    "1. ALAMEDA", "2. AMOROGTONG", "3. BAGACAYAN", "4. BALIBAGAN", "5. BOCLOD", "6. BUENAVISTA",
    "7. BUGA", "8. CALAMPITAO", "9. IGPIGUS", "10. LAKAY DOLDOL", "11. LUMANGAN", "12. LUTUNGAN",
    "13. MANTANGON", "14. SANTA BARBARA", "15. TABIAC", "16. TALAYATAY", "17. TAYTAY",
    "",
    bold("C. PORTION OF TIGBAUAN"),
    "1. BUYU-AN", "2. PORTION OF PARARA SUR", "3. PORTION OF SUPA",
    "",
    "We apologize for any inconvenience this scheduled power interruption may cause. Thank you for your understanding and cooperation.",
    "",
    "⚡ Power may be restored earlier than scheduled if the work is completed ahead of time. Please consider all power lines energized at all times.",
])

POSTS = [
    ("Thursday, December 10th, 2026 at 9:30am",
     "https://www.facebook.com/828238192880181/posts/1203882571982406",
     bold("ILECO I SPREADS CHRISTMAS JOY THROUGH GIFT-GIVING TO CATHOLIC CHURCHES ACROSS OUR COVERAGE AREA")
     + "\n\nChristmas is a season of sharing, caring, and giving."),
    ("Thursday, December 10th, 2026 at 9:00am", "https://www.facebook.com/photo.php", OUTAGE),
    ("Thursday, December 10th, 2026 at 6:07am",
     "https://www.facebook.com/186457585213767_1203758551994808",
     bold("ILECO I CHRISTMAS COUNTDOWN") + " ✨\n\n15 DAYS BEFORE CHRISTMAS! 🎅⚡"),
    ("Thursday, December 10th, 2026 at 5:00am",
     "https://www.facebook.com/828238192880181/posts/1203718068665523",
     "DECEMBER 7, 2026: CLEARING ACTIVITIES IN MAASIN!\n\n“REPUBLIC ACT 11361 - Anti-Obstruction of Power Lines Act”"),
    ("Wednesday, December 9th, 2026 at 9:06pm",
     "https://www.facebook.com/186457585213767",
     "Appreciation post ♥️♥️♥️"),
]


def post_html(time_str: str, link: str, text: str) -> str:
    msg = "<br>".join(escape(ln) for ln in text.split("\n"))
    return f"""<div class="fts-jal-single-fb-post">
 <div class="fts-jal-fb-right-wrap">
  <div class="fts-jal-fb-top-wrap">
   <div class="fts-jal-fb-user-thumb"><a href="https://www.facebook.com/186457585213767"></a></div>
   <span class="fts-jal-fb-user-name"><a href="https://www.facebook.com/186457585213767">Iloilo I Electric Cooperative, Inc.</a></span>
   <span class="fts-jal-fb-post-time">{escape(time_str)}</span>
   <div class="fts-clear"></div>
   <div class="fts-jal-fb-message">{msg}<div class="fts-clear"></div></div>
  </div>
  <a class="fts-view-on-facebook-url fts-jal-fb-see-more" href="{escape(link)}">View on Facebook</a>
 </div>
</div>"""


html = ('<!DOCTYPE html><html><body><h4>Official Facebook Page</h4>\n'
        '<div class="fts-jal-fb-group-display fts-simple-fb-wrapper">\n'
        + "\n".join(post_html(*p) for p in POSTS)
        + "\n</div></body></html>\n")
Path(__file__).with_name("feed_2026-12-10.html").write_text(html, encoding="utf-8")
