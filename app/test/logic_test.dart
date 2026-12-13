import 'dart:convert';
import 'dart:io';

import 'package:bantay_brownout/l10n/strings.dart';
import 'package:bantay_brownout/logic/names.dart';
import 'package:bantay_brownout/logic/relevance.dart';
import 'package:bantay_brownout/logic/timeline.dart';
import 'package:bantay_brownout/models/areas.dart';
import 'package:bantay_brownout/models/outage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final dir = AreaDirectory.parse(File('assets/areas.json').readAsStringSync());
  // The Dec 12, 2026 notice as the backend parsed it from ileco1.com.
  final feed = OutageFeed.fromJson(
      jsonDecode(File('test/fixtures/outages_2026-12-13.json').readAsStringSync()) as Map<String, dynamic>);
  final dec12 = feed.outages.single;

  String psgc(String town, String barangay) =>
      dir.byName(town)!.barangays.firstWhere((b) => b.name == barangay).psgc;
  Relevance rel(Outage o, String town, [String? barangay]) =>
      relevanceFor(o, o.areaFor(town)!, Follow(town, barangay == null ? null : psgc(town, barangay)), dir);

  group('names', () {
    test('case and punctuation do not matter', () {
      expect(nameKey('Buyu-An'), nameKey('BUYU-AN'));
      expect(nameKey('Sipitan Badiang'), nameKey('Sipitan-Badiang'));
      expect(nameKey('Gotera (Pob.)'), nameKey('GOTERA'));
      expect(nameKey('Sto. Niño'), nameKey('Santo Nino'));
    });

    test('exact matches', () {
      final m = resolveBarangay('BUYU-AN', dir.byName('Tigbauan')!);
      expect(m?.barangay.name, 'Buyu-an');
      expect(m?.exact, isTrue);
    });

    test("ILECO I's spellings from the Dec 12 notice match closely", () {
      for (final (town, notice, official) in [
        ('Guimbal', 'Bulungan', 'Buluangan'),
        ('Guimbal', 'Igocolo', 'Igcocolo'),
        ('Igbaras', 'Lakay Doldol', 'Lacay Dol-Dol'),
      ]) {
        final m = resolveBarangay(notice, dir.byName(town)!);
        expect(m?.barangay.name, official, reason: notice);
        expect(m?.exact, isFalse, reason: notice);
      }
    });

    test('every name in the Dec 12 notice resolves to a PSGC barangay', () {
      for (final a in dec12.areas) {
        for (final b in a.barangays) {
          expect(resolveBarangay(b.name, dir.byName(a.municipality)!), isNotNull, reason: b.name);
        }
      }
    });

    test('short form of a longer name, but not when ambiguous', () {
      final guimbal = dir.byName('Guimbal')!;
      expect(resolveBarangay('Balantad', guimbal)?.barangay.name, 'Balantad-Carlos Fruto (Pob.)');
      expect(resolveBarangay('Bongol', guimbal), isNull); // Bongol San Miguel / San Vicente
      expect(resolveBarangay('Parara', dir.byName('Tigbauan')!), isNull); // Norte / Sur
    });

    test('former names', () {
      expect(resolveBarangay('Roxas St.', dir.byName('San Miguel')!)?.barangay.name, 'Bgy. 1 Pob.');
    });

    test('unrelated names do not match', () {
      expect(resolveBarangay('Xyz', dir.byName('Oton')!), isNull);
      expect(resolveBarangay('Supa', dir.byName('Guimbal')!), isNull);
    });
  });

  group('relevance (Dec 12 notice)', () {
    test('whole_except: a barangay not in the list is affected', () {
      final r = rel(dec12, 'Guimbal', 'Nanga');
      expect(r.status, Status.affected);
      expect(r.why, Why.notExcepted);
    });

    test('whole_except: an excepted barangay is not affected', () {
      expect(rel(dec12, 'Guimbal', 'Bacong').status, Status.notAffected);
      expect(rel(dec12, 'Guimbal', 'Sipitan-Badiang').status, Status.notAffected);
    });

    test('whole_except: excepted under a different spelling is "may be affected"', () {
      final r = rel(dec12, 'Guimbal', 'Igcocolo');
      expect(r.status, Status.maybeAffected);
      expect(r.why, Why.exceptedSpelledDifferently);
      expect(r.noticeName, 'Igocolo');
    });

    test('portion: listed barangays are affected, "part of" kept', () {
      expect(rel(dec12, 'Tigbauan', 'Buyu-an').why, Why.listed);
      final r = rel(dec12, 'Tigbauan', 'Parara Sur');
      expect(r.status, Status.affected);
      expect(r.why, Why.partListed);
    });

    test('portion: listed under a different spelling is "may be affected"', () {
      final o = Outage.fromJson({
        'post_id': 's', 'kind': 'scheduled', 'title': '',
        'areas': [{'municipality': 'Tigbauan', 'scope': 'portion', 'barangays': [{'name': 'Parara Sr', 'portion': false}]}],
      });
      final r = rel(o, 'Tigbauan', 'Parara Sur');
      expect(r.status, Status.maybeAffected);
      expect(r.why, Why.listedSpelledDifferently);
      expect(rel(o, 'Tigbauan', 'Parara Norte').status, Status.notAffected);
    });

    test('portion: a barangay not listed is not affected', () {
      expect(rel(dec12, 'Tigbauan', 'Parara Norte').status, Status.notAffected);
    });

    test('no barangay set: may be affected unless the whole town is out', () {
      expect(rel(dec12, 'Tigbauan').status, Status.maybeAffected);
      expect(rel(dec12, 'Guimbal').status, Status.maybeAffected);
      const whole = Outage(postId: 'w', kind: OutageKind.emergency, title: '', areas: [OutageArea('Oton', AreaScope.whole)]);
      expect(rel(whole, 'Oton').status, Status.affected);
    });

    test('a truncated push is "may be affected" unless the whole town is out', () {
      final o = Outage.fromJson({
        'post_id': 't', 'kind': 'scheduled', 'title': '', 'truncated': true,
        'areas': [{'municipality': 'Miagao', 'scope': 'portion', 'barangays': <Object>[]}],
      });
      final r = relevanceFor(o, o.areas.single, Follow('Miagao', psgc('Miagao', 'Sapa')), dir);
      expect(r.status, Status.maybeAffected);
      expect(r.why, Why.noBarangayList);
    });

    test('only followed towns named in the notice count; most urgent wins', () {
      final rs = relevancesFor(dec12, [
        Follow('Guimbal', psgc('Guimbal', 'Bacong')),
        Follow('Oton'),
        Follow('Tigbauan', psgc('Tigbauan', 'Supa')),
      ], dir);
      expect(rs.map((r) => r.municipality), ['Guimbal', 'Tigbauan']);
      expect(overall(rs), Status.affected);
      expect(overall(const []), isNull);
    });
  });

  group('timeline', () {
    final before = DateTime.parse('2026-12-11T20:00:00+08:00');
    final during = DateTime.parse('2026-12-12T08:00:00+08:00');
    final after = DateTime.parse('2026-12-12T12:00:00+08:00');

    test('phases from the time window', () {
      expect(phaseOf(dec12, before), Phase.upcoming);
      expect(phaseOf(dec12, during), Phase.ongoing);
      expect(phaseOf(dec12, after), Phase.past);
    });

    test('date-only notices stay upcoming through that day in Manila', () {
      const o = Outage(postId: 'd', kind: OutageKind.scheduled, title: '', dates: ['2026-12-12']);
      expect(phaseOf(o, DateTime.parse('2026-12-12T23:30:00+08:00')), Phase.upcoming);
      expect(phaseOf(o, DateTime.parse('2026-12-13T00:30:00+08:00')), Phase.past);
    });

    test('filtering by town and stale feed', () {
      expect(forTowns(feed.outages, {'Oton'}), isEmpty);
      expect(forTowns(feed.outages, {'Oton', 'Igbaras'}), hasLength(1));
      // newest_post is Dec 10 09:30.
      expect(isStale(feed, DateTime.parse('2026-12-11T09:00:00+08:00')), isFalse);
      expect(isStale(feed, DateTime.parse('2026-12-13T14:39:00+08:00')), isTrue);
    });

    test('past notices are listed most recent first', () {
      Outage at(String id, String start) => Outage(
          postId: id, kind: OutageKind.scheduled, title: '',
          start: DateTime.parse(start), end: DateTime.parse(start).add(const Duration(hours: 2)));
      final t = buildTimeline(
          [at('a', '2026-12-01T08:00:00+08:00'), at('b', '2026-12-05T08:00:00+08:00'), at('c', '2026-12-20T08:00:00+08:00')],
          DateTime.parse('2026-12-13T00:00:00+08:00'));
      expect(t.past.map((o) => o.postId), ['b', 'a']);
      expect(t.upcoming.map((o) => o.postId), ['c']);
    });
  });

  group('strings', () {
    test('times are shown in Manila time', () {
      expect(strings.when(dec12), 'Sat, Dec 12 · 6:00 AM – 12:00 PM');
      final overnight = Outage(
          postId: 'n', kind: OutageKind.scheduled, title: '',
          start: DateTime.parse('2026-12-15T22:00:00+08:00'), end: DateTime.parse('2026-12-16T02:00:00+08:00'));
      expect(strings.when(overnight), 'Tue, Dec 15, 10:00 PM – Wed, Dec 16, 2:00 AM');
    });

    test('notification text', () {
      final r = rel(dec12, 'Tigbauan', 'Parara Sur');
      expect(strings.notificationTitle(dec12, 'Tigbauan'), 'Scheduled interruption: Tigbauan');
      expect(strings.notificationBody(dec12, r), 'Affected · Sat, Dec 12 · 6:00 AM – 12:00 PM');
      expect(strings.why(r), 'Part of Parara Sur is listed.');
    });
  });
}
