/// Everything the app keeps on the phone.
///
/// Uses SharedPreferencesAsync (no in-memory cache) because the push handler
/// runs in a separate background isolate and both must see the same data.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models/areas.dart';
import '../models/outage.dart';

/// A push the app received, kept for the Alerts tab.
class ReceivedAlert {
  ReceivedAlert({required this.receivedAt, required this.municipality, required this.outage});

  final DateTime receivedAt;
  final String municipality;
  final Outage outage;

  String get id => '${outage.postId}|$municipality';

  factory ReceivedAlert.fromJson(Map<String, dynamic> j) => ReceivedAlert(
        receivedAt: DateTime.parse(j['received_at'] as String),
        municipality: j['municipality'] as String,
        outage: Outage.fromJson(j['outage'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'received_at': receivedAt.toUtc().toIso8601String(),
        'municipality': municipality,
        'outage': outage.toJson(),
      };
}

class Store {
  Store([SharedPreferencesAsync? prefs]) : _p = prefs ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _p;

  static const _follows = 'follows';
  static const _topics = 'subscribed_topics';
  static const _feed = 'cached_feed';
  static const _inbox = 'inbox';

  Future<List<Follow>> follows() async {
    final raw = await _p.getString(_follows);
    if (raw == null) return [];
    return [for (final f in jsonDecode(raw) as List) Follow.fromJson(f as Map<String, dynamic>)];
  }

  Future<void> setFollows(List<Follow> follows) =>
      _p.setString(_follows, jsonEncode([for (final f in follows) f.toJson()]));

  /// Topics the app last subscribed to, so removed towns can be unsubscribed.
  Future<Set<String>> subscribedTopics() async => {...?await _p.getStringList(_topics)};

  Future<void> setSubscribedTopics(Set<String> topics) => _p.setStringList(_topics, topics.toList()..sort());

  /// The last outages.json downloaded, as text.
  Future<String?> cachedFeed() => _p.getString(_feed);

  Future<void> setCachedFeed(String json) => _p.setString(_feed, json);

  Future<List<ReceivedAlert>> inbox() async {
    final raw = await _p.getString(_inbox);
    if (raw == null) return [];
    final out = <ReceivedAlert>[];
    for (final item in jsonDecode(raw) as List) {
      try {
        out.add(ReceivedAlert.fromJson(item as Map<String, dynamic>));
      } on Object {
        // Skip entries saved by an older version that no longer parse.
      }
    }
    return out;
  }

  /// Adds [alert] at the top, replacing an earlier copy of the same notice.
  Future<void> addToInbox(ReceivedAlert alert) async {
    final items = [alert, ...(await inbox()).where((a) => a.id != alert.id)].take(inboxLimit);
    await _p.setString(_inbox, jsonEncode([for (final a in items) a.toJson()]));
  }
}

AreaDirectory? _areas;

/// The bundled town and barangay list.
Future<AreaDirectory> loadAreas() async =>
    _areas ??= AreaDirectory.parse(await rootBundle.loadString('assets/areas.json'));
