/// Towns and barangays from assets/areas.json, which
/// backend/tools/build_app_areas.py builds from backend/bantay/areas.py and
/// the PSGC. Do not edit the JSON by hand.
library;

import 'dart:convert';

class Barangay {
  const Barangay(this.name, this.psgc, [this.aliases = const []]);

  /// Official PSGC name, e.g. "Gotera (Pob.)".
  final String name;

  /// 10-digit PSGC code; what the app stores as the user's choice.
  final String psgc;

  /// Former names that notices may still use.
  final List<String> aliases;

  factory Barangay.fromJson(Map<String, dynamic> j) => Barangay(
        j['name'] as String,
        j['psgc'] as String,
        [for (final a in (j['aliases'] as List? ?? const [])) a as String],
      );
}

class Municipality {
  const Municipality(this.name, this.topic, this.barangays);

  final String name;

  /// FCM topic, e.g. "ileco1_san_joaquin".
  final String topic;
  final List<Barangay> barangays;

  Barangay? barangay(String? psgc) {
    if (psgc == null) return null;
    for (final b in barangays) {
      if (b.psgc == psgc) return b;
    }
    return null;
  }

  factory Municipality.fromJson(Map<String, dynamic> j) => Municipality(
        j['name'] as String,
        j['topic'] as String,
        [for (final b in j['barangays'] as List) Barangay.fromJson(b as Map<String, dynamic>)],
      );
}

class AreaDirectory {
  const AreaDirectory(this.municipalities);

  final List<Municipality> municipalities;

  Municipality? byName(String name) {
    for (final m in municipalities) {
      if (m.name == name) return m;
    }
    return null;
  }

  factory AreaDirectory.parse(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    return AreaDirectory([for (final m in j['municipalities'] as List) Municipality.fromJson(m as Map<String, dynamic>)]);
  }
}

/// A town the user follows, optionally with their barangay.
class Follow {
  const Follow(this.municipality, [this.barangayPsgc]);

  final String municipality;
  final String? barangayPsgc;

  factory Follow.fromJson(Map<String, dynamic> j) =>
      Follow(j['municipality'] as String, j['barangay'] as String?);

  Map<String, dynamic> toJson() => {'municipality': municipality, 'barangay': barangayPsgc};

  @override
  bool operator ==(Object other) =>
      other is Follow && other.municipality == municipality && other.barangayPsgc == barangayPsgc;

  @override
  int get hashCode => Object.hash(municipality, barangayPsgc);
}
