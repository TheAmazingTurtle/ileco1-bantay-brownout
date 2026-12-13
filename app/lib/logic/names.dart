/// Matching barangay names as ILECO I writes them to PSGC names.
///
/// Notices are typed by hand and do not always use PSGC spelling. Seen on
/// 2026-12-10: "Bulungan" (PSGC: Buluangan), "Igocolo" (Igcocolo),
/// "Lakay Doldol" (Lacay Dol-Dol). So besides an exact match (ignoring case,
/// spaces and punctuation), a name can match one PSGC barangay *closely*:
/// one or two letters off, or the start of a longer name ("Balantad" for
/// "Balantad-Carlos Fruto (Pob.)"), and no other barangay in the town as close.
/// Close matches are reported separately so the app can say "may be
/// affected" instead of being sure.
library;

import '../models/areas.dart';

/// Comparison key: upper case, letters and digits only, with common
/// abbreviations expanded. "Buyu-An" and "BUYU-AN" give the same key.
String nameKey(String name) {
  var s = name.toUpperCase();
  s = s.replaceAll('Ñ', 'N').replaceAll('ñ', 'N');
  s = s.replaceAll(RegExp(r'\([^)]*\)'), ' '); // "(Pob.)"
  s = s.replaceAll(RegExp(r'\bPOB(LACION)?\b\.?'), ' ');
  s = s.replaceAll(RegExp(r'^\s*(BRGY|BGY|BARANGAY)\b\.?'), ' ');
  s = s.replaceAll(RegExp(r'\bSTA\b\.?'), 'SANTA');
  s = s.replaceAll(RegExp(r'\bSTO\b\.?'), 'SANTO');
  return s.replaceAll(RegExp(r'[^A-Z0-9]'), '');
}

/// Edit distance (insertions, deletions, substitutions).
int editDistance(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Allowed spelling difference for a key of this length.
int _tolerance(int length) => length <= 4 ? 0 : (length <= 8 ? 1 : 2);

class NameMatch {
  const NameMatch(this.barangay, {required this.exact});

  final Barangay barangay;

  /// False when the notice spells it differently.
  final bool exact;
}

/// The PSGC barangay in [town] that a notice's [name] refers to, or null if
/// none is a clear match.
NameMatch? resolveBarangay(String name, Municipality town) {
  final k = nameKey(name);
  if (k.isEmpty) return null;

  final keys = <(Barangay, String)>[
    for (final b in town.barangays) ...[
      (b, nameKey(b.name)),
      for (final a in b.aliases) (b, nameKey(a)),
    ],
  ];

  for (final (b, bk) in keys) {
    if (bk == k) return NameMatch(b, exact: true);
  }

  // Closest spelling, if one barangay is clearly closest.
  final tol = _tolerance(k.length);
  if (tol > 0) {
    var best = tol + 1;
    final hits = <Barangay>{};
    for (final (b, bk) in keys) {
      if ((bk.length - k.length).abs() > tol) continue;
      final d = editDistance(k, bk);
      if (d < best) {
        best = d;
        hits
          ..clear()
          ..add(b);
      } else if (d == best) {
        hits.add(b);
      }
    }
    if (best <= tol && hits.length == 1) return NameMatch(hits.single, exact: false);
    if (hits.length > 1) return null;
  }

  // Short form of a longer name.
  if (k.length >= 5) {
    final hits = {for (final (b, bk) in keys) if (bk.startsWith(k)) b};
    if (hits.length == 1) return NameMatch(hits.single, exact: false);
  }
  return null;
}
