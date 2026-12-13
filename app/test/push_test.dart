import 'dart:convert';
import 'dart:io';

import 'package:bantay_brownout/data/store.dart';
import 'package:bantay_brownout/logic/relevance.dart';
import 'package:bantay_brownout/models/areas.dart';
import 'package:bantay_brownout/services/push.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  final dir = AreaDirectory.parse(File('assets/areas.json').readAsStringSync());
  // Exactly what backend/bantay/notify.py sends (backend/tests/test_notify.py
  // checks that it still does).
  final pushes = (jsonDecode(File('test/fixtures/push_data_2026-12-12.json').readAsStringSync()) as Map)
      .map((k, v) => MapEntry(k as String, (v as Map).cast<String, dynamic>()));

  late Store store;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    store = Store();
  });

  String psgc(String town, String name) => dir.byName(town)!.barangays.firstWhere((b) => b.name == name).psgc;

  test('affected barangay: alert, saved to inbox', () async {
    await store.setFollows([Follow('Tigbauan', psgc('Tigbauan', 'Supa'))]);
    final got = await receivePush(pushes['Tigbauan']!, store, dir);
    expect(got!.relevance.status, Status.affected);
    expect(got.relevance.why, Why.partListed);
    expect(got.relevance.status.shouldAlert, isTrue);
    final inbox = await store.inbox();
    expect(inbox.single.municipality, 'Tigbauan');
    expect(inbox.single.outage.reason, startsWith('To conduct relocation'));
  });

  test('excepted barangay: no alert, but still in the inbox', () async {
    await store.setFollows([Follow('Guimbal', psgc('Guimbal', 'Nahapay'))]);
    final got = await receivePush(pushes['Guimbal']!, store, dir);
    expect(got!.relevance.status, Status.notAffected);
    expect(got.relevance.status.shouldAlert, isFalse);
    expect(await store.inbox(), hasLength(1));
  });

  test('the same notice twice is kept once', () async {
    await store.setFollows([Follow('Guimbal')]);
    await receivePush(pushes['Guimbal']!, store, dir);
    await receivePush(pushes['Guimbal']!, store, dir);
    expect(await store.inbox(), hasLength(1));
  });

  test('ignores towns no longer followed and malformed data', () async {
    await store.setFollows([Follow('Oton')]);
    expect(await receivePush(pushes['Guimbal']!, store, dir), isNull);
    expect(await receivePush({'municipality': 'Oton', 'outage': 'not json'}, store, dir), isNull);
    expect(await receivePush({}, store, dir), isNull);
    expect(await store.inbox(), isEmpty);
  });

  test('stored alerts round-trip with the same times', () async {
    await store.setFollows([Follow('Tigbauan')]);
    final got = await receivePush(pushes['Tigbauan']!, store, dir);
    final saved = (await store.inbox()).single;
    expect(saved.outage.start, got!.alert.outage.start);
    expect(saved.outage.areas.single.barangays.map((b) => b.name), ['Buyu-An', 'Parara Sur', 'Supa']);
  });
}
