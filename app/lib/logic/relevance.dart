/// Does a notice affect the user's barangay?
///
///   whole         -> affected
///   whole_except  -> affected unless their barangay is in the list
///   portion/listed-> affected if listed ("part of" when portion=true)
///   no barangay set, or no list in the notice -> may be affected
///
/// Only a clear answer says "not affected": when the notice spells the
/// user's barangay differently (see names.dart) the answer is "may be
/// affected", so an alert is still shown.
library;

import '../models/areas.dart';
import '../models/outage.dart';
import 'names.dart';

enum Status {
  affected,
  maybeAffected,
  notAffected;

  /// Higher is more urgent.
  int get rank => switch (this) { affected => 2, maybeAffected => 1, notAffected => 0 };

  bool get shouldAlert => this != notAffected;
}

enum Why {
  wholeTown,
  notExcepted,
  excepted,
  exceptedSpelledDifferently,
  listed,
  partListed,
  listedSpelledDifferently,
  notListed,
  noBarangaySet,
  noBarangayList,
}

class Relevance {
  const Relevance(this.municipality, this.status, this.why,
      {this.barangay, this.noticeName, this.unmatched = const []});

  final String municipality;
  final Status status;
  final Why why;

  /// The user's barangay, if set.
  final Barangay? barangay;

  /// How the notice wrote the user's barangay, when it was not spelled exactly.
  final String? noticeName;

  /// Names in the notice's list that match no barangay in the town.
  final List<String> unmatched;
}

Relevance relevanceFor(Outage outage, OutageArea area, Follow follow, AreaDirectory dir) {
  final town = dir.byName(area.municipality);
  final mine = town?.barangay(follow.barangayPsgc);
  final muni = area.municipality;

  Relevance r(Status s, Why w, {String? noticeName, List<String> unmatched = const []}) =>
      Relevance(muni, s, w, barangay: mine, noticeName: noticeName, unmatched: unmatched);

  if (area.scope == AreaScope.whole) return r(Status.affected, Why.wholeTown);
  final list = area.barangays;
  final noList = outage.truncated || list.isEmpty;
  if (area.scope == AreaScope.wholeExcept && list.isEmpty && !outage.truncated) {
    return r(Status.affected, Why.wholeTown);
  }
  if (mine == null || town == null) return r(Status.maybeAffected, Why.noBarangaySet);
  if (noList) return r(Status.maybeAffected, Why.noBarangayList);

  NoticeBarangay? exact, close;
  final unmatched = <String>[];
  for (final nb in list) {
    final m = resolveBarangay(nb.name, town);
    if (m == null) {
      unmatched.add(nb.name);
    } else if (m.barangay.psgc == mine.psgc) {
      if (m.exact) {
        exact ??= nb;
      } else {
        close ??= nb;
      }
    }
  }

  if (area.scope == AreaScope.wholeExcept) {
    if (exact != null) return r(Status.notAffected, Why.excepted, unmatched: unmatched);
    if (close != null) {
      return r(Status.maybeAffected, Why.exceptedSpelledDifferently, noticeName: close.name, unmatched: unmatched);
    }
    return r(Status.affected, Why.notExcepted, unmatched: unmatched);
  }

  // portion / listed
  if (exact != null) {
    return r(Status.affected, exact.portion ? Why.partListed : Why.listed, unmatched: unmatched);
  }
  if (close != null) {
    return r(Status.maybeAffected, Why.listedSpelledDifferently, noticeName: close.name, unmatched: unmatched);
  }
  return r(Status.notAffected, Why.notListed, unmatched: unmatched);
}

/// One result per followed town that the notice names.
List<Relevance> relevancesFor(Outage outage, List<Follow> follows, AreaDirectory dir) => [
      for (final f in follows)
        if (outage.areaFor(f.municipality) case final area?) relevanceFor(outage, area, f, dir),
    ];

/// The most urgent status among [rs], or null if there are none.
Status? overall(Iterable<Relevance> rs) {
  Status? best;
  for (final r in rs) {
    if (best == null || r.status.rank > best.rank) best = r.status;
  }
  return best;
}
