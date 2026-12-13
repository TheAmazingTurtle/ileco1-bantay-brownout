/// Every user-visible string in the app.
///
/// To add Hiligaynon: copy [EnStrings] to `HilStrings implements AppStrings`,
/// translate it, and return it from [stringsFor] for language code "hil".
/// Plain classes (not BuildContext lookups) are used because the push
/// handler builds notification text in a background isolate with no widgets.
library;

import 'package:intl/intl.dart';

import '../logic/relevance.dart';
import '../logic/timeline.dart';
import '../models/outage.dart';

abstract class AppStrings {
  String get appTitle;

  // Onboarding and settings
  String get pickTownsTitle;
  String get pickTownsBody;
  String get pickAtLeastOneTown;
  String get pickBarangaysTitle;
  String get pickBarangaysBody;
  String get barangayNotSet;
  String get searchBarangay;
  String get noBarangayMatches;
  String get clearBarangay;
  String get barangaySource;
  String get next;
  String get back;
  String get save;
  String get settings;
  String get myTowns;
  String get editTowns;
  String get barangay;
  String get done;

  // Home
  String get tabInterruptions;
  String get tabAlerts;
  String lastUpdated(DateTime t);
  String get notLoadedYet;
  String get staleFeed;
  String get openIlecoFacebook;
  String get happeningNow;
  String get upcoming;
  String past(int n);
  String get nothingUpcoming;
  String get loadFailedShowingSaved;
  String get loadFailed;
  String get pushNotConfigured;
  String get notificationsDenied;
  String get viewOnFacebook;
  String get reason;
  String postedOn(DateTime t);

  // Alerts tab
  String get alertsEmpty;
  String receivedOn(DateTime t);

  // Notices
  String kind(OutageKind k);
  /// [kind] matters for notices that end an interruption (restored,
  /// cancelled): "Affected" would read wrongly there.
  String status(Status s, [OutageKind kind = OutageKind.scheduled]);
  String why(Relevance r);
  String when(Outage o);
  String get affectedAreas;
  String scope(AreaScope s);
  String get partOf;
  String unmatched(List<String> names);
  String get details;

  // Notifications
  String get channelName;
  String get channelDescription;
  String notificationTitle(Outage o, String municipality);
  String notificationBody(Outage o, Relevance r);
}

AppStrings stringsFor(String? languageCode) => switch (languageCode) {
      _ => const EnStrings(),
    };

/// The strings in use. Set once at start-up.
AppStrings strings = const EnStrings();

class EnStrings implements AppStrings {
  const EnStrings();

  static final _day = DateFormat('EEE, MMM d');
  static final _clock = DateFormat('h:mm a');
  static final _stamp = DateFormat('MMM d, h:mm a');

  String _stampOf(DateTime t) => _stamp.format(toManila(t));

  @override
  String get appTitle => 'Bantay Brownout';

  @override
  String get pickTownsTitle => 'Which towns do you want alerts for?';
  @override
  String get pickTownsBody =>
      'You will get ILECO I power interruption notices for these towns. You can follow more than one.';
  @override
  String get pickAtLeastOneTown => 'Pick at least one town.';
  @override
  String get pickBarangaysTitle => 'Your barangay (optional)';
  @override
  String get pickBarangaysBody =>
      'Choose your barangay so the app can tell whether a notice affects you. '
      'Without it, notices that cover only part of a town show as "may be affected".';
  @override
  String get barangayNotSet => 'Barangay not set';
  @override
  String get searchBarangay => 'Search barangay';
  @override
  String get noBarangayMatches => 'No barangay with that name.';
  @override
  String get clearBarangay => "Don't set a barangay";
  @override
  String get barangaySource => 'Barangay names are from the PSGC (Philippine Statistics Authority).';
  @override
  String get next => 'Next';
  @override
  String get back => 'Back';
  @override
  String get save => 'Save';
  @override
  String get settings => 'Settings';
  @override
  String get myTowns => 'My towns';
  @override
  String get editTowns => 'Change towns and barangays';
  @override
  String get barangay => 'Barangay';
  @override
  String get done => 'Done';

  @override
  String get tabInterruptions => 'Interruptions';
  @override
  String get tabAlerts => 'Alerts';
  @override
  String lastUpdated(DateTime t) => 'Last updated ${_stampOf(t)}';
  @override
  String get notLoadedYet => 'Not loaded yet. Pull down to refresh.';
  @override
  String get staleFeed => "ILECO I's website feed may be delayed; check their Facebook page.";
  @override
  String get openIlecoFacebook => 'Open Facebook page';
  @override
  String get happeningNow => 'Happening now';
  @override
  String get upcoming => 'Upcoming';
  @override
  String past(int n) => 'Past ($n)';
  @override
  String get nothingUpcoming => 'No upcoming interruptions for your towns.';
  @override
  String get loadFailedShowingSaved => 'Could not load the latest list. Showing the last saved copy.';
  @override
  String get loadFailed => 'Could not load the list. Check your connection and pull down to try again.';
  @override
  String get pushNotConfigured =>
      'Push alerts are not set up in this build (Firebase is not configured). The list below still works.';
  @override
  String get notificationsDenied =>
      'Notifications are off for this app. Turn them on in your phone settings to get alerts.';
  @override
  String get viewOnFacebook => 'View on Facebook';
  @override
  String get reason => 'Reason';
  @override
  String postedOn(DateTime t) => 'Posted ${_stampOf(t)}';

  @override
  String get alertsEmpty =>
      'No alerts yet. Notices pushed for your towns appear here, including ones that do not affect your barangay.';
  @override
  String receivedOn(DateTime t) => 'Received ${_stampOf(t)}';

  @override
  String kind(OutageKind k) => switch (k) {
        OutageKind.scheduled => 'Scheduled interruption',
        OutageKind.unscheduled => 'Unscheduled interruption',
        OutageKind.emergency => 'Emergency interruption',
        OutageKind.restored => 'Power restored',
        OutageKind.cancelled => 'Interruption cancelled',
        OutageKind.rescheduled => 'Interruption rescheduled',
        OutageKind.unknown => 'Advisory',
      };

  @override
  String status(Status s, [OutageKind kind = OutageKind.scheduled]) =>
      switch ((s, kind == OutageKind.restored || kind == OutageKind.cancelled)) {
        (Status.affected, false) => 'Affected',
        (Status.maybeAffected, false) => 'May be affected',
        (Status.notAffected, false) => 'Not affected',
        (Status.affected, true) => 'Your area',
        (Status.maybeAffected, true) => 'May be your area',
        (Status.notAffected, true) => 'Not your area',
      };

  @override
  String why(Relevance r) {
    final b = r.barangay?.name ?? '';
    final t = r.municipality;
    return switch (r.why) {
      Why.wholeTown => 'All of $t is included.',
      Why.notExcepted => '$b is not one of the excepted barangays.',
      Why.excepted => '$b is excepted.',
      Why.exceptedSpelledDifferently => 'The notice excepts "${r.noticeName}", which may be $b.',
      Why.listed => '$b is listed.',
      Why.partListed => 'Part of $b is listed.',
      Why.listedSpelledDifferently => 'The notice lists "${r.noticeName}", which may be $b.',
      Why.notListed => '$b is not listed.',
      Why.noBarangaySet => 'Only part of $t is included. Set your barangay to know for sure.',
      Why.noBarangayList => 'The barangay list for $t did not fit in the alert; open the notice for details.',
    };
  }

  @override
  String when(Outage o) {
    final s = o.start, e = o.end;
    if (s != null && e != null) {
      final ms = toManila(s), me = toManila(e);
      final sameDay = manilaDate(s) == manilaDate(e);
      return sameDay
          ? '${_day.format(ms)} · ${_clock.format(ms)} – ${_clock.format(me)}'
          : '${_day.format(ms)}, ${_clock.format(ms)} – ${_day.format(me)}, ${_clock.format(me)}';
    }
    if (o.dates.isNotEmpty) {
      return o.dates.map((d) => _day.format(DateTime.parse(d))).join(', ');
    }
    return 'Date not stated';
  }

  @override
  String get affectedAreas => 'Affected areas';
  @override
  String scope(AreaScope s) => switch (s) {
        AreaScope.whole => 'Whole town',
        AreaScope.wholeExcept => 'Whole town except:',
        AreaScope.portion => 'Only these barangays:',
        AreaScope.listed => 'Barangays named:',
      };
  @override
  String get partOf => '(part)';
  @override
  String unmatched(List<String> names) =>
      'Not matched to a PSGC barangay name: ${names.join(', ')}. Check the notice if one of these is yours.';

  @override
  String get details => 'Details';

  @override
  String get channelName => 'Power interruption alerts';
  @override
  String get channelDescription => 'ILECO I notices that affect or may affect your barangay';
  @override
  String notificationTitle(Outage o, String municipality) => '${kind(o.kind)}: $municipality';
  @override
  String notificationBody(Outage o, Relevance r) => '${status(r.status, o.kind)} · ${when(o)}';
}
