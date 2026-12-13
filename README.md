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

## App

Flutter app in [`app/`](app/README.md): pick towns and (optionally) your
barangay; get an alert only when a notice affects or may affect your
barangay; see upcoming and past notices. Setup steps, Firebase, and a
checklist are in [app/README.md](app/README.md).

## Hosting (GitHub Actions, free)

[`.github/workflows/bantay.yml`](.github/workflows/bantay.yml) runs the
backend about every 15 minutes:

1. restores `state.json` from the **`bantay-data`** branch,
2. runs `python -m bantay --fcm-credentials …` with the service-account JSON
   from the repository secret **`FCM_SERVICE_ACCOUNT`** (written to a temp
   file and deleted afterwards; without the secret it is a dry run),
3. pushes `state.json` and `outages.json` back to `bantay-data`, as a single
   commit that replaces the previous one. So the branch never grows, and
   `main` is never touched.

The app reads
`https://raw.githubusercontent.com/TheAmazingTurtle/ileco1-bantay-brownout/bantay-data/outages.json`
(set in `app/lib/config.dart`). GitHub caches raw files for about 5 minutes.

**Setup:** Settings → Secrets and variables → Actions → **New repository
secret**, name `FCM_SERVICE_ACCOUNT`, value: the whole service-account JSON
file. Then Actions → **Check ileco1.com** → **Run workflow** once. The first
run only records the posts already on the site; alerts start with the next
new notice.

### Trade-offs

- **Timing is approximate.** GitHub doesn't guarantee scheduled times: runs
  often start 5–30 minutes late, and at busy times some are skipped. The
  cron is set to :07/:22/:37/:52 to avoid the top of the hour, which is the
  worst. For power notices posted hours or days ahead this is usually fine.
  Since ileco1.com shows only the 5 newest posts, a gap of several hours on
  a busy posting day could miss one.
- **Public repository: free and unlimited.** Each run takes well under a
  minute, and Actions minutes are unlimited for public repositories. The
  repository contains no secrets (the Firebase files are gitignored and the
  key is an encrypted secret), so it can be public.
- **Private repository: doesn't fit.** The Free plan gives private
  repositories 2,000 Actions minutes a month, and each run is billed as at
  least one minute: 96 runs a day is about 2,900 minutes a month. Every 30
  minutes (~1,450) would fit, but the app couldn't read `outages.json`
  anyway: `raw.githubusercontent.com` needs a login for private repositories,
  and GitHub Pages on private repositories needs a paid plan.
- **Scheduled workflows stop after 60 days without repository activity**
  (public repositories). The workflow's own pushes should count as activity,
  but if GitHub ever disables it you'll get an email; re-enable it under
  Actions.
- Failed runs (ileco1.com down, layout changed) show as red ✗ in Actions and
  GitHub emails you. The app's "Last updated" time stops moving, so the
  problem is visible there too.

### Alternatives

- **On-time triggers, still free:** keep Actions, but have a free external
  cron service (e.g. cron-job.org) call the workflow's `workflow_dispatch`
  API every 15 minutes, using a fine-grained token limited to this
  repository's Actions. External triggers start promptly. This still needs
  a public repository for the free minutes.
- **If the repository must stay private:** run `python -m bantay --loop 900`
  on an always-on machine: an Oracle Cloud *Always Free* VM, a Raspberry Pi,
  or an old laptop, as a systemd service. Publish `outages.json` somewhere
  public, e.g. Firebase Hosting (free Spark plan, same project as FCM), and
  point `OUTAGES_URL` at it. Timing is exact, but you maintain a server.
