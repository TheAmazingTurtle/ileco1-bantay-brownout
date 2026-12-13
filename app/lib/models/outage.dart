/// Mirrors the backend's Outage dataclass (backend/bantay/outage.py) and the
/// data/outages.json file. Keep the two in step.
library;

enum OutageKind { scheduled, unscheduled, emergency, restored, cancelled, rescheduled, unknown }

/// How a notice describes a town's affected area.
enum AreaScope {
  /// The whole town.
  whole,

  /// The whole town except the listed barangays.
  wholeExcept,

  /// Only the listed barangays (some only in part).
  portion,

  /// The town is named, with or without a barangay list.
  listed,
}

class NoticeBarangay {
  const NoticeBarangay(this.name, {this.portion = false});

  /// Name as written in the notice, e.g. "Buyu-An".
  final String name;

  /// True for "PORTION OF ..." entries: only part of the barangay.
  final bool portion;

  factory NoticeBarangay.fromJson(Map<String, dynamic> j) =>
      NoticeBarangay(j['name'] as String? ?? '', portion: j['portion'] as bool? ?? false);

  Map<String, dynamic> toJson() => {'name': name, 'portion': portion};
}

class OutageArea {
  const OutageArea(this.municipality, this.scope, [this.barangays = const []]);

  final String municipality;
  final AreaScope scope;
  final List<NoticeBarangay> barangays;

  static AreaScope _scope(String? s) => switch (s) {
        'whole' => AreaScope.whole,
        'whole_except' => AreaScope.wholeExcept,
        'portion' => AreaScope.portion,
        _ => AreaScope.listed,
      };

  static const _scopeNames = {
    AreaScope.whole: 'whole',
    AreaScope.wholeExcept: 'whole_except',
    AreaScope.portion: 'portion',
    AreaScope.listed: 'listed',
  };

  factory OutageArea.fromJson(Map<String, dynamic> j) => OutageArea(
        j['municipality'] as String? ?? '',
        _scope(j['scope'] as String?),
        [for (final b in (j['barangays'] as List? ?? const [])) NoticeBarangay.fromJson(b as Map<String, dynamic>)],
      );

  Map<String, dynamic> toJson() => {
        'municipality': municipality,
        'scope': _scopeNames[scope],
        'barangays': [for (final b in barangays) b.toJson()],
      };
}

class Outage {
  const Outage({
    required this.postId,
    required this.kind,
    required this.title,
    this.dates = const [],
    this.start,
    this.end,
    this.reason,
    this.areas = const [],
    this.postedAt,
    this.url,
    this.truncated = false,
  });

  final String postId;
  final OutageKind kind;
  final String title;

  /// Dates mentioned in the notice, "YYYY-MM-DD" (Manila).
  final List<String> dates;
  final DateTime? start;
  final DateTime? end;
  final String? reason;
  final List<OutageArea> areas;
  final DateTime? postedAt;

  /// The post on Facebook.
  final String? url;

  /// Set by the backend when a push had to leave out the barangay list to fit
  /// FCM's size limit.
  final bool truncated;

  OutageArea? areaFor(String municipality) {
    for (final a in areas) {
      if (a.municipality == municipality) return a;
    }
    return null;
  }

  static DateTime? _time(Object? v) => v is String && v.isNotEmpty ? DateTime.tryParse(v) : null;

  factory Outage.fromJson(Map<String, dynamic> j) => Outage(
        postId: j['post_id'] as String? ?? '',
        kind: OutageKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => OutageKind.unknown),
        title: j['title'] as String? ?? '',
        dates: [for (final d in (j['dates'] as List? ?? const [])) d as String],
        start: _time(j['start']),
        end: _time(j['end']),
        reason: j['reason'] as String?,
        areas: [for (final a in (j['areas'] as List? ?? const [])) OutageArea.fromJson(a as Map<String, dynamic>)],
        postedAt: _time(j['posted_at']),
        url: j['url'] as String?,
        truncated: j['truncated'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'post_id': postId,
        'kind': kind.name,
        'title': title,
        'dates': dates,
        'start': start?.toIso8601String(),
        'end': end?.toIso8601String(),
        'reason': reason,
        'areas': [for (final a in areas) a.toJson()],
        'posted_at': postedAt?.toIso8601String(),
        'url': url,
        if (truncated) 'truncated': true,
      };
}

/// data/outages.json as published by the backend.
class OutageFeed {
  const OutageFeed({this.updated, this.newestPost, this.outages = const []});

  /// When the backend last checked ileco1.com.
  final DateTime? updated;

  /// Time of the newest post on ileco1.com's feed.
  final DateTime? newestPost;
  final List<Outage> outages;

  factory OutageFeed.fromJson(Map<String, dynamic> j) => OutageFeed(
        updated: Outage._time(j['updated']),
        newestPost: Outage._time(j['newest_post']),
        outages: [for (final o in (j['outages'] as List? ?? const [])) Outage.fromJson(o as Map<String, dynamic>)],
      );
}
