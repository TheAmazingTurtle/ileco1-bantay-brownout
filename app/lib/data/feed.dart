/// Downloads outages.json, falling back to the last saved copy when offline.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/outage.dart';
import 'store.dart';

class FeedResult {
  const FeedResult(this.feed, {this.fromCache = false, this.failed = false});

  /// Null when nothing could be loaded and nothing was saved.
  final OutageFeed? feed;

  /// True when [feed] is the saved copy because the download failed.
  final bool fromCache;
  final bool failed;
}

class FeedRepository {
  FeedRepository(this._store, {http.Client? client, this.url = outagesUrl}) : _client = client ?? http.Client();

  final Store _store;
  final http.Client _client;
  final String url;

  /// The saved copy, for showing something before the download finishes.
  Future<OutageFeed?> cached() async {
    final raw = await _store.cachedFeed();
    if (raw == null) return null;
    try {
      return OutageFeed.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  Future<FeedResult> refresh() async {
    try {
      final resp = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (resp.statusCode != 200) throw http.ClientException('HTTP ${resp.statusCode}', Uri.parse(url));
      final body = utf8.decode(resp.bodyBytes);
      final feed = OutageFeed.fromJson(jsonDecode(body) as Map<String, dynamic>);
      await _store.setCachedFeed(body);
      return FeedResult(feed);
    } on Object {
      final saved = await cached();
      return FeedResult(saved, fromCache: saved != null, failed: true);
    }
  }
}
