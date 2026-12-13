/// Sorting notices into happening now / upcoming / past, in Manila time.
library;

import '../models/outage.dart';

const manilaOffset = Duration(hours: 8);

/// [t] shifted so its UTC fields read as Manila wall-clock time, whatever
/// time zone the phone is set to. Format the result with its own fields only.
DateTime toManila(DateTime t) => t.toUtc().add(manilaOffset);

/// Today's date in Manila as "YYYY-MM-DD".
String manilaDate(DateTime now) => toManila(now).toIso8601String().substring(0, 10);

enum Phase { ongoing, upcoming, past }

/// Notices without a time window count as current for this long after posting.
const _undatedWindow = Duration(hours: 24);

Phase phaseOf(Outage o, DateTime now) {
  final start = o.start, end = o.end;
  if (start != null && end != null) {
    if (!now.isBefore(end)) return Phase.past;
    return now.isBefore(start) ? Phase.upcoming : Phase.ongoing;
  }
  if (o.dates.isNotEmpty) {
    final today = manilaDate(now);
    final last = ([...o.dates]..sort()).last;
    return last.compareTo(today) >= 0 ? Phase.upcoming : Phase.past;
  }
  final posted = o.postedAt;
  if (posted != null && now.difference(posted) < _undatedWindow) return Phase.upcoming;
  return Phase.past;
}

class Timeline {
  const Timeline(this.ongoing, this.upcoming, this.past);

  final List<Outage> ongoing;
  final List<Outage> upcoming;

  /// Most recent first.
  final List<Outage> past;
}

/// Sort key: start time, else first date, else posting time.
String _when(Outage o) =>
    o.start?.toUtc().toIso8601String() ??
    (o.dates.isNotEmpty ? '${o.dates.first}T00' : o.postedAt?.toUtc().toIso8601String() ?? '');

Timeline buildTimeline(Iterable<Outage> outages, DateTime now) {
  final on = <Outage>[], up = <Outage>[], past = <Outage>[];
  for (final o in outages) {
    switch (phaseOf(o, now)) {
      case Phase.ongoing:
        on.add(o);
      case Phase.upcoming:
        up.add(o);
      case Phase.past:
        past.add(o);
    }
  }
  int asc(Outage a, Outage b) => _when(a).compareTo(_when(b));
  on.sort(asc);
  up.sort(asc);
  past.sort((a, b) => asc(b, a));
  return Timeline(on, up, past);
}

/// Notices that name at least one of [towns].
Iterable<Outage> forTowns(Iterable<Outage> outages, Set<String> towns) =>
    outages.where((o) => o.areas.any((a) => towns.contains(a.municipality)));

/// True when the newest post on ileco1.com is older than [limit]: the
/// website's copy of the Facebook feed may be lagging.
bool isStale(OutageFeed feed, DateTime now, {Duration limit = const Duration(hours: 24)}) {
  final newest = feed.newestPost;
  return newest != null && now.difference(newest) > limit;
}
