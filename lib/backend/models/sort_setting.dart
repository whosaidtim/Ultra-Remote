import 'dart:convert';

import 'sort_mode.dart';

/// Sortier-Einstellung einer Kategorie.
///
/// [scopeKey] benennt die Kategorie, z. B. `home_rooms`, `home_remotes` oder
/// `room:<id>`. [customOrder] enthält die IDs in benutzerdefinierter
/// Reihenfolge.
class SortSetting {
  final String scopeKey;
  final SortMode mode;
  final List<String> customOrder;

  const SortSetting({
    required this.scopeKey,
    this.mode = SortMode.az,
    this.customOrder = const <String>[],
  });

  SortSetting copyWith({
    SortMode? mode,
    List<String>? customOrder,
  }) {
    return SortSetting(
      scopeKey: scopeKey,
      mode: mode ?? this.mode,
      customOrder: customOrder ?? this.customOrder,
    );
  }

  /// Serialisiert die benutzerdefinierte Reihenfolge für die Datenbank.
  static String encodeOrder(List<String> ids) => jsonEncode(ids);

  /// Liest die benutzerdefinierte Reihenfolge aus der Datenbank.
  static List<String> decodeOrder(String? json) {
    if (json == null || json.isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) {
        return decoded.whereType<String>().toList(growable: false);
      }
    } on FormatException {
      // Ungültige Altwerte werden wie eine leere Reihenfolge behandelt.
    }
    return const <String>[];
  }
}

/// Sortiert [items] gemäß [setting].
///
/// Bei benutzerdefinierter Reihenfolge stehen Elemente, deren ID nicht in
/// [SortSetting.customOrder] vorkommt, am Ende (in ihrer ursprünglichen
/// Reihenfolge). Die Eingabeliste bleibt unverändert.
List<T> sortBySetting<T>(
  List<T> items,
  SortSetting setting, {
  required String Function(T) idOf,
  required String Function(T) nameOf,
}) {
  final result = List<T>.of(items);
  switch (setting.mode) {
    case SortMode.az:
      result.sort((a, b) => _compareNames(nameOf(a), nameOf(b), idOf(a), idOf(b)));
    case SortMode.za:
      result.sort((a, b) => _compareNames(nameOf(b), nameOf(a), idOf(b), idOf(a)));
    case SortMode.custom:
      final indexById = <String, int>{};
      for (var i = 0; i < setting.customOrder.length; i++) {
        indexById.putIfAbsent(setting.customOrder[i], () => i);
      }
      final originalIndex = <T, int>{};
      for (var i = 0; i < result.length; i++) {
        originalIndex[result[i]] = i;
      }
      result.sort((a, b) {
        final ia = indexById[idOf(a)];
        final ib = indexById[idOf(b)];
        if (ia != null && ib != null) return ia.compareTo(ib);
        if (ia != null) return -1;
        if (ib != null) return 1;
        return (originalIndex[a] ?? 0).compareTo(originalIndex[b] ?? 0);
      });
  }
  return result;
}

int _compareNames(String a, String b, String idA, String idB) {
  final primary = a.toLowerCase().compareTo(b.toLowerCase());
  if (primary != 0) return primary;
  return idA.compareTo(idB);
}
