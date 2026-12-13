import 'dart:convert';
import 'dart:io';

import 'package:bantay_brownout/data/feed.dart';
import 'package:bantay_brownout/data/store.dart';
import 'package:bantay_brownout/main.dart';
import 'package:bantay_brownout/models/areas.dart';
import 'package:bantay_brownout/ui/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  final areas = AreaDirectory.parse(File('assets/areas.json').readAsStringSync());
  final fixture = jsonDecode(File('test/fixtures/outages_2026-12-13.json').readAsStringSync()) as Map<String, dynamic>;
  final dec12 = (fixture['outages'] as List).single as Map<String, dynamic>;

  String iso(DateTime t) => t.toUtc().toIso8601String();

  /// outages.json with the Dec 12 notice as a past one, plus a copy moved
  /// to tomorrow.
  String feedJson({required DateTime newestPost}) {
    final now = DateTime.now();
    final tomorrow = now.add(const Duration(days: 1));
    return jsonEncode({
      'updated': iso(now),
      'newest_post': iso(newestPost),
      'outages': [
        {...dec12, 'post_id': 'future', 'dates': <String>[], 'start': iso(tomorrow),
         'end': iso(tomorrow.add(const Duration(hours: 4)))},
        dec12,
      ],
    });
  }

  late Store store;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    store = Store();
  });

  Future<void> pumpApp(WidgetTester tester, List<Follow> follows, String body) async {
    await store.setFollows(follows);
    final client = MockClient((_) async => http.Response(body, 200, headers: {'content-type': 'application/json'}));
    final state = AppState(store: store, areas: areas, follows: follows, feed: FeedRepository(store, client: client));
    await tester.pumpWidget(BantayApp(state: state));
    await tester.pumpAndSettle();
  }

  String psgc(String town, String name) => areas.byName(town)!.barangays.firstWhere((b) => b.name == name).psgc;

  testWidgets('first run: pick a town and barangay, then see the home screen', (tester) async {
    await pumpApp(tester, [], feedJson(newestPost: DateTime.now()));
    expect(find.text('Which towns do you want alerts for?'), findsOneWidget);

    await tester.tap(find.text('Guimbal'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Barangay not set'), findsOneWidget);
    await tester.tap(find.text('Guimbal'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'igc');
    await tester.pump();
    expect(find.text('Igcocolo'), findsOneWidget);
    expect(find.text('Nanga'), findsNothing);
    await tester.tap(find.text('Igcocolo'));
    await tester.pumpAndSettle();
    expect(find.text('Igcocolo'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await store.follows(), [Follow('Guimbal', psgc('Guimbal', 'Igcocolo'))]);
    expect(find.text('Upcoming'), findsOneWidget);
    // Igcocolo is excepted, but the notice spells it "Igocolo".
    expect(find.text('May be affected'), findsWidgets);
  });

  testWidgets('home: upcoming notice with my status, past collapsed, last updated', (tester) async {
    await pumpApp(tester, [Follow('Tigbauan', psgc('Tigbauan', 'Parara Sur'))], feedJson(newestPost: DateTime.now()));

    expect(find.textContaining('Last updated'), findsOneWidget);
    expect(find.text('Affected'), findsOneWidget);
    expect(find.textContaining('Part of Parara Sur is listed.'), findsOneWidget);
    expect(find.text('View on Facebook'), findsOneWidget);
    expect(find.text('Past (1)'), findsOneWidget);
    expect(find.textContaining("website feed may be delayed"), findsNothing);
    // Push is not configured in tests.
    expect(find.textContaining('Push alerts are not set up'), findsOneWidget);
  });

  testWidgets('stale feed warning when the newest post is over 24 hours old', (tester) async {
    await pumpApp(tester, [Follow('Oton')], feedJson(newestPost: DateTime.now().subtract(const Duration(hours: 30))));
    expect(find.text("ILECO I's website feed may be delayed; check their Facebook page."), findsOneWidget);
    expect(find.text('No upcoming interruptions for your towns.'), findsOneWidget);
  });

  testWidgets('offline: shows the saved copy', (tester) async {
    await store.setCachedFeed(feedJson(newestPost: DateTime.now()));
    await store.setFollows([Follow('Igbaras')]);
    final client = MockClient((_) async => throw const SocketException('offline'));
    final state = AppState(store: store, areas: areas, follows: [Follow('Igbaras')], feed: FeedRepository(store, client: client));
    await tester.pumpWidget(BantayApp(state: state));
    await tester.pumpAndSettle();
    expect(find.text('Could not load the latest list. Showing the last saved copy.'), findsOneWidget);
    expect(find.text('May be affected'), findsOneWidget);
  });
}
