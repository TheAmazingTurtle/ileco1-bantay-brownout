# ILECO I Bantay Brownout

Push alerts for ILECO I power interruptions, by municipality.

ILECO I posts interruption notices on its Facebook page. Their website,
[ileco1.com](https://ileco1.com/), shows the 5 newest Facebook posts in an
"Official Facebook Page" section (the Feed Them Social WordPress plugin). The
backend reads that section, never facebook.com itself, picks out outage
notices, and sends a push notification to each affected municipality's
Firebase Cloud Messaging topic.

## Backend

```bash
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

python -m bantay                 # check once, dry run (prints what it would send)
python -m bantay --loop 900      # check every 15 minutes
python -m bantay --loop 900 --fcm-credentials service-account.json   # really send
python -m pytest -q              # tests
```

It writes:

- `data/state.json`: posts already handled, so nothing is sent twice. On the
  first run it records the posts already on the page without alerting (use
  `--notify-existing` to alert anyway).
- `data/outages.json`: recent notices, parsed, for the app to show as a list.

### What it extracts

From a notice like *NOTICE OF SCHEDULED POWER INTERRUPTION / DECEMBER 12,
2026 (SATURDAY) / 6:00 A.M. - 12:00 P.M.*, it gets:

- kind: scheduled, unscheduled, emergency, restored, cancelled, rescheduled
- date(s) and start/end time (Asia/Manila)
- reason
- affected areas per municipality: `whole`, `whole_except` (with the excepted
  barangays), `portion` (with the listed barangays), or `listed`

Posts use bold Unicode letters, emoji and occasionally look-alike letters from
other alphabets (a Cyrillic "О" in "IGOCOLО"); these are normalized first.

### Push topics

One topic per municipality: `ileco1_guimbal`, `ileco1_san_joaquin`, ... (see
`bantay/areas.py`). The app subscribes the user to their town's topic. Each
message carries that town's part of the notice in `data.outage` (JSON), so the
app can check the user's barangay and say "not affected" for excepted ones.

Message format (all values are strings, as FCM requires):

| key            | value                                                    |
|----------------|----------------------------------------------------------|
| `title`        | `Scheduled interruption: Guimbal`                        |
| `body`         | `Sat Dec 12, 6:00 AM - 12:00 PM \| whole town except 8 barangays` |
| `municipality` | `Guimbal`                                                |
| `outage`       | JSON of `Outage` with only this town in `areas`; has `"truncated": true` and an empty barangay list if the list would push the message over FCM's 4 KB limit |

On Android the message is **data-only** (no `notification` block), so the app
decides whether to show an alert for the user's barangay even when it is
closed. On iOS it also carries an APNs alert with the same title and body,
shown to every subscriber of the topic.

### Known limits

- **The website feed can lag Facebook by days.** On 2026-12-13 the site's
  newest post was from Dec 10 while Facebook already had a Dec 15 notice. The
  backend logs a warning when the newest post is older than `--stale-hours`
  (default 24).
- Only 5 posts are shown, so poll often (every 15-30 minutes).
- Notices posted only as images (no text) are not read.
- If ILECO I changes the site or plugin, `parse_feed` needs updating; the
  test fixture in `backend/tests/fixtures/` shows the expected markup.
