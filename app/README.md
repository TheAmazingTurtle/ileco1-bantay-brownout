# Bantay Brownout (app)

Flutter app for ILECO I power interruption alerts. Android first; the iOS
project is set up but has not been built or tested on a device.

- **Onboarding:** pick one or more towns, then (optionally) your barangay in
  each, from the official PSGC list bundled in `assets/areas.json`.
- **Push alerts:** subscribes to each town's FCM topic (`ileco1_guimbal`, ...).
  For every notice it decides whether *your barangay* is affected and shows a
  notification only for **Affected** or **May be affected**. Every notice,
  including **Not affected** ones, is kept in the **Alerts** tab.
- **Interruptions tab:** ongoing and upcoming notices for your towns from
  `outages.json`, with date, time window (Philippine time), reason, your
  status and a "View on Facebook" link. Past notices are collapsed. Pull to
  refresh. Shows "Last updated", and a warning when ileco1.com's newest post
  is over 24 hours old (the site's copy of the Facebook feed lags at times).

## How "affected" is decided

`lib/logic/relevance.dart`, using the area in the notice for your town:

| Notice says                  | Your barangay                      | Result |
|------------------------------|------------------------------------|--------|
| whole town                   | any, or not set                    | Affected |
| whole town except a list     | not in the list                    | Affected |
|                              | in the list                        | Not affected |
| only listed barangays        | listed                             | Affected ("part of" for PORTION OF) |
|                              | not listed                         | Not affected |
| except-list or listed        | not set                            | May be affected |
| except-list or listed        | the notice spells it a little differently | May be affected |
| listed, but the list was cut to fit the push | set                | May be affected |

Names are compared ignoring case, spaces and punctuation (`Buyu-An` =
`BUYU-AN`), with `(Pob.)`, `Brgy.`, `Sta.`/`Sto.` and `ñ` normalised.

ILECO I's notices don't always use PSGC spelling. The Dec 12, 2026 notice
had "Bulungan" (PSGC: Buluangan), "Igocolo" (Igcocolo) and "Lakay Doldol"
(Lacay Dol-Dol). A name that is one or two letters off, or the start of a
longer name ("Balantad" for "Balantad-Carlos Fruto (Pob.)"), matches when no
other barangay in the town is as close. Because a close match isn't certain,
it gives **May be affected**, never **Not affected**. Names in a notice that
match no barangay at all are listed on the notice's detail screen.

## Code map

```
lib/
  main.dart                    start-up: notifications, Firebase, saved towns
  config.dart                  outages.json URL, ILECO I Facebook page, limits
  l10n/strings.dart            every user-visible string (add Hiligaynon here)
  models/                      Outage (mirrors backend/bantay/outage.py), towns
  logic/                       name matching, relevance, timeline (pure Dart)
  data/                        on-phone storage; outages.json download + offline copy
  services/push.dart           FCM topics and incoming pushes (all app states)
  services/notifications.dart  local notifications
  ui/                          onboarding, home tabs, notice detail
assets/areas.json              towns + PSGC barangays (generated; see Maintenance)
test/                          logic, push and widget tests; fixtures shared with the backend
```

## Setup

### 1. Tools

- Flutter SDK, stable channel, 3.50 or newer:
  <https://docs.flutter.dev/get-started/install/linux>
- Android Studio (it installs the Android SDK). In **SDK Manager**, install
  **Android SDK Platform 37** (needed by `flutter_local_notifications`).
  Then run `flutter doctor` and fix anything it reports under Android.
- An Android phone with **Developer options → USB debugging** turned on.

### 2. Firebase project (you do this, with your Google account)

1. Go to <https://console.firebase.google.com> → **Create a project** (e.g.
   `bantay-brownout`). Google Analytics is not needed. The free **Spark**
   plan is enough: FCM is free.
2. **Add app → Android.** Package name, exactly:
   `io.github.theamazingturtle.bantay_brownout`
   (to use another, change `applicationId` in `android/app/build.gradle.kts`
   first). Skip the SHA-1 and "Add Firebase SDK" steps: the Gradle setup is
   already done.
3. Download **google-services.json** and put it at
   **`app/android/app/google-services.json`**.
   It's in `.gitignore`; don't commit it. Without it the app still builds
   and shows the list, with a note that push alerts aren't set up.
4. **Service account for the backend:** ⚙ Project settings → **Service
   accounts** → **Generate new private key**. This file can send pushes to
   all your users, so treat it like a password: keep it outside the repository
   (e.g. `~/secrets/bantay-fcm.json`) and never commit it. Its contents go
   into the GitHub secret `FCM_SERVICE_ACCOUNT` (main README, "Hosting").
5. *(iOS, later)* Add an iOS app with bundle ID
   `io.github.theamazingturtle.bantayBrownout`, add **GoogleService-Info.plist**
   to `app/ios/Runner/` through Xcode, add the **Push Notifications** and
   **Background Modes → Remote notifications** capabilities, and upload an
   APNs key under Project settings → Cloud Messaging. This needs a Mac and a
   paid Apple Developer account.

### 3. Run on your phone

```bash
cd app
flutter pub get
flutter devices          # your phone should be listed
flutter run              # debug build: installs and starts the app
flutter test             # tests
```

For an APK you can install without a cable, or share:

```bash
flutter build apk --release
# -> build/app/outputs/flutter-apk/app-release.apk
```

Release builds are signed with the debug key. That's fine for your own and
friends' phones; publishing on Google Play needs your own signing key
(<https://docs.flutter.dev/deployment/android>).

The app reads `outages.json` from the URL in `lib/config.dart` (the
`bantay-data` branch of this repository). To use another copy:
`flutter run --dart-define=OUTAGES_URL=https://.../outages.json`.

### 4. Test alerts

Real notices are rare, so `backend/tools/send_test_push.py` sends a made-up
notice (tomorrow, 8 AM to 12 PM) to the topic `ileco1_test`. Only **debug**
builds (`flutter run`) subscribe to it, so people using a release build never
get one. Test alerts show "[TEST]" in the title.

In the app, follow Tigbauan with barangay **Parara Sur**, then:

```bash
cd backend && source .venv/bin/activate
KEY=~/secrets/bantay-fcm.json
python tools/send_test_push.py --credentials $KEY --town Tigbauan --scope portion --barangay "~Parara Sur"
    # alert: Affected, "Part of Parara Sur is listed." (~ means PORTION OF)
python tools/send_test_push.py --credentials $KEY --town Tigbauan --scope portion --barangay Supa
    # no alert; Alerts tab shows Not affected
python tools/send_test_push.py --credentials $KEY --town Tigbauan --scope whole_except --barangay "Parara Sur"
    # no alert (excepted)
python tools/send_test_push.py --credentials $KEY --town Tigbauan --scope whole_except --barangay "Parara Sr"
    # alert: May be affected (spelled differently)
```

Try each with the app **open**, in the **background** (Home button), and
**closed** (swiped away from recent apps). Two Android behaviours to know:
**Force stop** in the app's settings blocks all pushes until you open the app
again. And some phones (Xiaomi, Oppo, Vivo, Realme, Huawei) stop background
apps to save battery; if alerts don't arrive while the app is closed, allow
**Autostart** and set battery use to **Unrestricted** for Bantay Brownout.

## Maintenance

- **Towns or barangays change:** edit `backend/bantay/areas.py` (the single
  source of truth), run `python tools/build_app_areas.py` in `backend/`, and
  commit `app/assets/areas.json`. A backend test fails if the two disagree.
  The PSGC names come from psgc.gitlab.io, which republishes PSA's data (PSA's
  own site blocks scripts). Its codes and names matched psgc.cloud for all
  630 barangays on 2026-12-13.
- **Push or outages.json format changes:** update `lib/models/outage.dart` and
  regenerate `test/fixtures/push_data_2026-12-12.json` (see
  `backend/tests/test_notify.py::test_push_matches_the_apps_fixture`). Tests
  on both sides read that file, so a one-sided change fails.
- **Adding Hiligaynon:** in `lib/l10n/strings.dart`, copy `EnStrings` to
  `HilStrings`, translate it, and return it from `stringsFor('hil')`. Then add
  a language setting that sets `strings` at start-up *and* in
  `firebaseBackgroundHandler`, because notification text is built there too.

## Known limits

- **iOS shows every notice for your towns.** iOS doesn't reliably wake apps
  for data-only pushes, so the backend gives iOS a normal alert, and the
  barangay check only shows inside the app. Filtering on iOS would need a
  Notification Service Extension.
- Notices are only as fresh as ileco1.com's copy of the Facebook feed, plus
  the backend's schedule (about every 15 minutes, sometimes later; see the
  main README). Notices posted only as an image are not read.
- Times are always shown in Philippine time, whatever the phone's time zone.

## Checklist: what you need to do

- [ ] Install Flutter and Android Studio (Android SDK Platform 37); `flutter doctor` is clean.
- [ ] Create the Firebase project and register the Android app
      `io.github.theamazingturtle.bantay_brownout`.
- [ ] Put `google-services.json` in `app/android/app/` (don't commit it).
- [ ] Generate the service-account key; store it outside the repo.
- [ ] Decide public vs private repository (main README, "Hosting"). The app's
      default `outages.json` URL only works if the repository is **public**.
- [ ] Add the repository secret `FCM_SERVICE_ACCOUNT` (paste the whole JSON file).
- [ ] Push to GitHub, open **Actions → Check ileco1.com → Run workflow** once,
      and check that the `bantay-data` branch appears with `outages.json`.
- [ ] `flutter run` on your phone; pick towns; check the Interruptions tab loads.
- [ ] Send the test pushes above; check open / background / closed.
- [ ] `flutter build apk --release` and install it for daily use.
- [ ] *(Later)* iOS: Mac, Apple Developer account, APNs key, `GoogleService-Info.plist`.
