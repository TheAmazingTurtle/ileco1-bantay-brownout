# Privacy Policy: Bantay Brownout

*Effective: December 13, 2026*

Bantay Brownout is a free, non-commercial student project that alerts
residents of ILECO I's franchise area (Iloilo, Philippines) about power
interruptions. It is not made by, or affiliated with, Iloilo I Electric
Cooperative, Inc. (ILECO I) or Meta.

The short version: the app has no accounts, collects no names, phone numbers,
locations or contacts, and shows no ads. Your choices stay on your phone.

## What the service reads

The service reads ILECO I's **public** posts about power interruptions: from
the "Official Facebook Page" section of [ileco1.com](https://ileco1.com/), and,
if Meta approves it, from ILECO I's public Facebook Page through Meta's Graph
API. From each notice it keeps only the outage details: kind of notice, date
and time, reason, affected towns and barangays, posting time and the link to
the post. It does not read or store comments, reactions, or information about
people who interact with the page.

The parsed notices (up to the 100 most recent) are published as a public file
so the app can show them. They contain no personal data.

## What the app stores on your phone

- The towns you follow and, if you choose one, your barangay in each
- Notices the app received (the 50 most recent), for the Alerts tab
- A copy of the latest notice list, so it works offline

This information never leaves your phone. The app has no user accounts and
does not send your barangay anywhere: the decision whether a notice affects
you is made on the phone.

## Services the app uses

- **Firebase Cloud Messaging (Google)** delivers alerts. Your phone gets a
  push token from Google and is subscribed to one topic per town you follow
  (for example `ileco1_guimbal`). Google handles these under its own policy:
  <https://firebase.google.com/support/privacy>. The app does not use Firebase
  Analytics or any other analytics or advertising service.
- **GitHub** hosts the notice list the app downloads
  (`raw.githubusercontent.com`). As with any web request, GitHub receives your
  IP address: <https://docs.github.com/site-policy/privacy-policies/github-general-privacy-statement>.
- **"View on Facebook"** links open in your browser or the Facebook app, under
  Meta's own policies.

## Sharing

No data is sold, shared, or used for advertising.

## Data deletion

There is no account and no personal data on any server to delete.

- **To delete everything the app stored:** uninstall Bantay Brownout, or go
  to Android **Settings → Apps → Bantay Brownout → Storage → Clear storage**.
  This also ends your town subscriptions.
- **To stop alerts for a town:** remove it in the app (⚙ Settings).

If you have a question or want to confirm deletion, open an issue at
<https://github.com/TheAmazingTurtle/ileco1-bantay-brownout/issues>.

## Children

The app is a general-audience utility and does not knowingly collect data
from anyone, including children.

## Changes

Changes to this policy are published in this file, with a new effective date.
The full history is in the repository's commit log.

## Contact

<https://github.com/TheAmazingTurtle/ileco1-bantay-brownout/issues>
