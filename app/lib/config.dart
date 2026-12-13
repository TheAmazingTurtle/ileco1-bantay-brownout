/// Where the app gets its data. Override at build time with
/// `flutter run --dart-define=OUTAGES_URL=https://...`.
library;

/// outages.json published by the GitHub Actions workflow
/// (.github/workflows/bantay.yml) on the `bantay-data` branch.
const outagesUrl = String.fromEnvironment(
  'OUTAGES_URL',
  defaultValue: 'https://raw.githubusercontent.com/TheAmazingTurtle/ileco1-bantay-brownout/bantay-data/outages.json',
);

/// ILECO I's Facebook page, as linked from the feed on ileco1.com.
const ilecoFacebookPage = 'https://www.facebook.com/186457585213767';

/// Warn when the newest post on ileco1.com is older than this.
const staleAfter = Duration(hours: 24);

/// How many received alerts to keep in the Alerts tab.
const inboxLimit = 50;
