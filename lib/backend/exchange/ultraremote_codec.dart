import 'dart:convert';

import '../models/ir_code.dart';
import '../models/ir_key.dart';
import '../models/popup_code.dart';
import '../models/macro.dart';
import '../models/remote_device.dart';
import '../models/room.dart';
import '../models/ultra_remote_package.dart';

/// Fehler beim Lesen oder Schreiben einer `.ultraremote`-Datei
/// (deutsche Meldung, direkt in der Oberfläche anzeigbar).
class UltraRemoteFormatException implements Exception {
  final String message;

  const UltraRemoteFormatException(this.message);

  @override
  String toString() => message;
}

/// JSON-Codec für das `.ultraremote`-Dateiformat.
///
/// Aufbau (Version 1; die App ist noch nicht veröffentlicht, daher wird
/// nur diese eine Version gelesen – ältere und neuere Dateien werden
/// mit einer deutschen Meldung abgelehnt):
/// ```json
/// {
///   "format": "ultraremote",
///   "version": 1,
///   "app": "Ultra Remote",
///   "exportedAt": "2026-12-19T12:00:00.000Z",
///   "scope": "full",
///   "rooms": [...],
///   "remotes": [ { ..., "gridColumns": 4, "keySpacing": 12,
///                  "keys": [ { ..., "gridRow": 0, "gridColumn": 0,
///                              "colSpan": 1, "rowSpan": 1,
///                              "colorValue": 4278190080,
///                              "buttonShape": "rounded",
///                              "freeX": 1.5, "freeY": 0.25,
///                              "freeW": 1.25, "freeH": 1,
///                              "showLabel": false,
///                              "code": {...} } ] } ],
///   "macros": [ { ..., "steps": [...] } ]
/// }
/// ```
///
/// Beim Schreiben mit `includeLayout: false` im Paket entfallen alle
/// Layoutfelder (`gridColumns`, `keySpacing`, `gridRow`, `gridColumn`, `colSpan`,
/// `rowSpan`, `colorValue`, `buttonShape` sowie die Freiform-Felder
/// `freeX`/`freeY`/`freeW`/`freeH` und `showLabel`); die Tasten bleiben
/// in Listenreihenfolge und erhalten beim Empfänger die Standardform
/// `'rounded'`, kein Freiform-Layout und `showLabel` = `true`.
/// Fehlen die Layoutfelder in einer Datei (layoutfreier Export), werden
/// Zeile und Spalte aus der Position abgeleitet (Spalte = Position %
/// Spaltenzahl, Zeile = Position ~/ Spaltenzahl; Spaltenzahl aus
/// `gridColumns`, sonst 4) – die Anzeige muss dafür keinen Sonderfall
/// mehr behandeln. Fehlt `buttonShape` (layoutfreier Export), wird
/// `'rounded'` angenommen; unbekannte Kennungen fallen ebenfalls auf
/// `'rounded'` zurück. Freiform-Felder werden nur geschrieben, wenn sie
/// gesetzt sind, und `showLabel` nur, wenn es `false` ist (konsistent:
/// Weglassen bedeutet Empfänger-Default `true` bzw. kein
/// Freiform-Layout). `keySpacing` wird nur mit Layout und nur bei
/// Abweichung vom Standard (10 dp) geschrieben; Weglassen bedeutet
/// beim Empfänger 10 dp. Beim Lesen wird ein vorhandener Wert
/// (Zahl, endlich) auf 0–24 dp geklemmt, sonst gilt 10 dp.
class UltraRemoteCodec {
  static const String formatId = 'ultraremote';
  static const int currentVersion = 1;
  static const String appName = 'Ultra Remote';
  static const String fileExtension = '.ultraremote';
  static const String mimeType = 'application/x-ultraremote';

  const UltraRemoteCodec();

  /// Serialisiert ein Paket als JSON-Text.
  String encode(UltraRemotePackage package, {bool pretty = true}) {
    final map = <String, dynamic>{
      'format': formatId,
      'version': currentVersion,
      'app': appName,
      'exportedAt': package.exportedAt.toUtc().toIso8601String(),
      'scope': package.scope.id,
      'rooms': package.rooms.map(_roomToJson).toList(),
      'remotes': package.remotes
          .map((remote) => _remoteToJson(
                remote,
                includeLayout: package.includeLayout,
              ))
          .toList(),
      'macros': package.macros.map(_macroToJson).toList(),
    };
    return pretty
        ? const JsonEncoder.withIndent('  ').convert(map)
        : jsonEncode(map);
  }

  /// Liest ein Paket aus JSON-Text; wirft [UltraRemoteFormatException].
  UltraRemotePackage decode(String jsonText) {
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (error) {
      throw UltraRemoteFormatException(
        'Die Datei enthält kein gültiges JSON (${error.message}).',
      );
    }
    if (decoded is! Map) {
      throw const UltraRemoteFormatException(
        'Die Datei enthält kein Ultra-Remote-Paket (JSON-Objekt erwartet).',
      );
    }
    final json = Map<String, dynamic>.from(decoded);

    if (json['format'] != formatId) {
      throw const UltraRemoteFormatException(
        'Die Datei ist kein Ultra-Remote-Paket (Feld „format“ fehlt oder ist falsch).',
      );
    }
    final version = json['version'];
    if (version is! int) {
      throw const UltraRemoteFormatException(
        'Die Datei enthält keine gültige Versionsangabe.',
      );
    }
    if (version != currentVersion) {
      throw UltraRemoteFormatException(
        version > currentVersion
            ? 'Die Datei wurde mit einer neueren Version von Ultra Remote '
                'erstellt (Version $version). Diese App unterstützt '
                'Version $currentVersion.'
            : 'Die Datei im Format Version $version wird nicht unterstützt. '
                'Bitte die Datei mit der aktuellen App erneut exportieren '
                '(unterstützt wird Version $currentVersion).',
      );
    }

    final now = DateTime.now().toUtc();
    final rooms = <Room>[];
    for (final entry in _readList(json['rooms'], 'rooms')) {
      rooms.add(_roomFromJson(_asMap(entry, 'Raum')));
    }

    final remotes = <RemoteWithKeys>[];
    for (final entry in _readList(json['remotes'], 'remotes')) {
      remotes.add(_remoteFromJson(_asMap(entry, 'Fernbedienung'), now));
    }

    final macros = <MacroWithSteps>[];
    for (final entry in _readList(json['macros'], 'macros')) {
      macros.add(_macroFromJson(_asMap(entry, 'Makro'), now));
    }

    final exportedAt =
        DateTime.tryParse(json['exportedAt'] as String? ?? '') ?? now;

    return UltraRemotePackage(
      scope: UltraRemoteScope.fromId(json['scope'] as String?),
      exportedAt: exportedAt,
      rooms: rooms,
      remotes: remotes,
      macros: macros,
    );
  }

  // ---------------------------------------------------------------------
  // Serialisierung
  // ---------------------------------------------------------------------

  Map<String, dynamic> _roomToJson(Room room) => <String, dynamic>{
        'id': room.id,
        'name': room.name,
        'iconKey': room.iconKey,
        if (room.colorValue != null) 'colorValue': room.colorValue,
        'createdAt': room.createdAt.toUtc().toIso8601String(),
        'updatedAt': room.updatedAt.toUtc().toIso8601String(),
      };

  Map<String, dynamic> _remoteToJson(
    RemoteWithKeys remote, {
    required bool includeLayout,
  }) {
    final d = remote.device;
    // Mit Layout in Rasterreihenfolge schreiben, ohne Layout unverändert
    // in der übergebenen Listenreihenfolge (die `position` bleibt erhalten).
    final keys = includeLayout
        ? (List<IrKey>.of(remote.keys)
          ..sort((a, b) {
            final byRow = a.gridRow.compareTo(b.gridRow);
            if (byRow != 0) return byRow;
            final byColumn = a.gridColumn.compareTo(b.gridColumn);
            if (byColumn != 0) return byColumn;
            return a.position.compareTo(b.position);
          }))
        : remote.keys;
    // Kachel-Abstand normalisiert (0–24, sonst Standard); geschrieben
    // wird er nur mit Layout und nur, wenn er vom Standard abweicht.
    final keySpacing = RemoteDevice.normalizeKeySpacing(d.keySpacing);
    return <String, dynamic>{
      'id': d.id,
      'name': d.name,
      'roomId': d.roomId,
      'category': d.category.id,
      'brand': d.brand,
      'model': d.model,
      'iconKey': d.iconKey,
      'isFavorite': d.isFavorite,
      if (includeLayout) 'gridColumns': d.gridColumns,
      if (includeLayout && keySpacing != RemoteDevice.defaultKeySpacing)
        'keySpacing': keySpacing,
      // Popup-Tasten sind Inhalt (kein Layout) und werden immer
      // mitgeschrieben, wenn vorhanden.
      if (d.popupEntries.isNotEmpty)
        'popupEntries': <Map<String, dynamic>>[
          for (final entry in d.popupEntries) entry.toJson(),
        ],
      'createdAt': d.createdAt.toUtc().toIso8601String(),
      'updatedAt': d.updatedAt.toUtc().toIso8601String(),
      'keys': <Map<String, dynamic>>[
        for (var i = 0; i < keys.length; i++)
          <String, dynamic>{
            'id': keys[i].id,
            'label': keys[i].label,
            'iconKey': keys[i].iconKey,
            'position': i,
            if (includeLayout) ...<String, dynamic>{
              'gridRow': keys[i].gridRow,
              'gridColumn': keys[i].gridColumn,
              'colSpan': keys[i].colSpan,
              'rowSpan': keys[i].rowSpan,
              if (keys[i].colorValue != null)
                'colorValue': keys[i].colorValue,
              'buttonShape':
                  IrButtonShape.normalize(keys[i].buttonShape),
              // Freiform: nur schreiben, wenn gesetzt.
              if (keys[i].freeX != null) 'freeX': keys[i].freeX,
              if (keys[i].freeY != null) 'freeY': keys[i].freeY,
              if (keys[i].freeW != null) 'freeW': keys[i].freeW,
              if (keys[i].freeH != null) 'freeH': keys[i].freeH,
              // Nur bei `false` schreiben; Weglassen = Default `true`.
              if (!keys[i].showLabel) 'showLabel': false,
            },
            'code': keys[i].code.toJson(),
            'createdAt': keys[i].createdAt.toUtc().toIso8601String(),
          },
      ],
    };
  }

  Map<String, dynamic> _macroToJson(MacroWithSteps macro) {
    final m = macro.macro;
    return <String, dynamic>{
      'id': m.id,
      'name': m.name,
      'iconKey': m.iconKey,
      'description': m.description,
      'createdAt': m.createdAt.toUtc().toIso8601String(),
      'updatedAt': m.updatedAt.toUtc().toIso8601String(),
      'steps': <Map<String, dynamic>>[
        for (var i = 0; i < macro.steps.length; i++)
          <String, dynamic>{
            'id': macro.steps[i].id,
            'label': macro.steps[i].label,
            'position': i,
            'code': macro.steps[i].code.toJson(),
            'delayMsAfter': macro.steps[i].delayMsAfter,
          },
      ],
    };
  }

  // ---------------------------------------------------------------------
  // Deserialisierung
  // ---------------------------------------------------------------------

  List<dynamic> _readList(Object? raw, String field) {
    if (raw == null) return const <dynamic>[];
    if (raw is! List) {
      throw UltraRemoteFormatException(
        'Das Feld „$field“ muss eine Liste sein.',
      );
    }
    return raw;
  }

  Map<String, dynamic> _asMap(Object? raw, String context) {
    if (raw is! Map) {
      throw UltraRemoteFormatException('$context: Objekt erwartet.');
    }
    return Map<String, dynamic>.from(raw);
  }

  String _requireString(Map<String, dynamic> json, String key, String context) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw UltraRemoteFormatException('$context: Feld „$key“ fehlt oder ist leer.');
    }
    return value.trim();
  }

  IrCode _readCode(Object? raw, String context) {
    if (raw is! Map) {
      throw UltraRemoteFormatException('$context: IR-Code fehlt.');
    }
    try {
      return IrCode.fromJson(Map<String, dynamic>.from(raw));
    } on FormatException catch (error) {
      throw UltraRemoteFormatException('$context: ${error.message}');
    }
  }

  /// Freiform-Position: ungültig/fehlend → `null`
  /// (ganzzahliges Raster gilt), negativ → `null`.
  double? _readFreePosition(Object? raw) {
    if (raw is! num) return null;
    final value = raw.toDouble();
    return value.isFinite && value >= 0 ? value : null;
  }

  /// Kachel-Abstand lesen: fehlend/keine Zahl/nicht endlich → Standard
  /// (10 dp), sonst auf 0–24 dp geklemmt (zentrale Klemmung in
  /// [RemoteDevice.normalizeKeySpacing]).
  double _readKeySpacing(Object? raw) {
    if (raw is! num) return RemoteDevice.defaultKeySpacing;
    return RemoteDevice.normalizeKeySpacing(raw.toDouble());
  }

  /// Freiform-Größe: ungültig/fehlend/≤ 0 → `null`
  /// (aus `colSpan`/`rowSpan` ableiten).
  double? _readFreeSize(Object? raw) {
    if (raw is! num) return null;
    final value = raw.toDouble();
    return value.isFinite && value > 0 ? value : null;
  }

  DateTime _readDate(Map<String, dynamic> json, String key, DateTime fallback) {
    final raw = json[key];
    if (raw is String) {
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) return parsed.toUtc();
    }
    return fallback;
  }

  Room _roomFromJson(Map<String, dynamic> json) {
    final id = _requireString(json, 'id', 'Raum');
    final name = _requireString(json, 'name', 'Raum „$id“');
    final color = json['colorValue'];
    final now = DateTime.now().toUtc();
    return Room(
      id: id,
      name: name,
      iconKey: json['iconKey'] is String ? json['iconKey'] as String : 'other',
      colorValue: color is int ? color : null,
      createdAt: _readDate(json, 'createdAt', now),
      updatedAt: _readDate(json, 'updatedAt', now),
    );
  }

  RemoteWithKeys _remoteFromJson(Map<String, dynamic> json, DateTime now) {
    final id = _requireString(json, 'id', 'Fernbedienung');
    final name = _requireString(json, 'name', 'Fernbedienung „$id“');
    final context = 'Fernbedienung „$name“';
    // Spaltenzahl vor den Tasten lesen: Sie wird für die Ableitung des
    // Layouts bei layoutfreien Exporten benötigt.
    final rawGridColumns = json['gridColumns'];
    // Bereich 2–12 wie im Repository (feineres Raster).
    final gridColumns = rawGridColumns is int
        ? rawGridColumns.clamp(2, 12)
        : 4;
    // Kachel-Abstand: fehlend/ungültig → Standard 10 dp, sonst 0–24 dp.
    final keySpacing = _readKeySpacing(json['keySpacing']);
    final keys = <IrKey>[];
    final rawKeys = _readList(json['keys'], 'keys');
    for (var i = 0; i < rawKeys.length; i++) {
      final keyJson = _asMap(rawKeys[i], '$context, Taste ${i + 1}');
      final keyId = _requireString(keyJson, 'id', '$context, Taste ${i + 1}');
      final label = _requireString(keyJson, 'label', '$context, Taste „$keyId“');
      final keyContext = '$context, Taste „$label“';
      final rawPosition = keyJson['position'];
      final position = rawPosition is int && rawPosition >= 0 ? rawPosition : i;
      // Layout: Vorhandene Werte übernehmen, sonst aus der Position in
      // ein sequenzielles Raster umrechnen (siehe Klassen-Doku).
      final rawGridRow = keyJson['gridRow'];
      final rawGridColumn = keyJson['gridColumn'];
      final gridRow = rawGridRow is int && rawGridRow >= 0
          ? rawGridRow
          : position ~/ gridColumns;
      final gridColumn = rawGridColumn is int && rawGridColumn >= 0
          ? rawGridColumn
          : position % gridColumns;
      final rawColSpan = keyJson['colSpan'];
      final colSpan = rawColSpan is int && rawColSpan >= 1
          ? rawColSpan.clamp(1, gridColumns)
          : 1;
      final rawRowSpan = keyJson['rowSpan'];
      final rowSpan = rawRowSpan is int && rawRowSpan >= 1 ? rawRowSpan : 1;
      final rawColor = keyJson['colorValue'];
      // Button-Form: Fehlt das Feld (layoutfreier Export) oder ist die
      // Kennung unbekannt, gilt 'rounded'.
      final rawButtonShape = keyJson['buttonShape'];
      final buttonShape = rawButtonShape is String
          ? IrButtonShape.normalize(rawButtonShape)
          : 'rounded';
      // Freiform + Bezeichnungssichtbarkeit: Fehlen die Felder
      // (layoutfreier Export), gilt kein Freiform-Layout bzw.
      // `showLabel` = `true`.
      final rawShowLabel = keyJson['showLabel'];
      final showLabel = rawShowLabel is bool ? rawShowLabel : true;
      keys.add(
        IrKey(
          id: keyId,
          remoteId: id,
          label: label,
          iconKey: keyJson['iconKey'] is String ? keyJson['iconKey'] as String : null,
          position: position,
          gridRow: gridRow,
          gridColumn: gridColumn,
          colSpan: colSpan,
          rowSpan: rowSpan,
          colorValue: rawColor is int ? rawColor : null,
          buttonShape: buttonShape,
          freeX: _readFreePosition(keyJson['freeX']),
          freeY: _readFreePosition(keyJson['freeY']),
          freeW: _readFreeSize(keyJson['freeW']),
          freeH: _readFreeSize(keyJson['freeH']),
          showLabel: showLabel,
          code: _readCode(keyJson['code'], keyContext),
          createdAt: _readDate(keyJson, 'createdAt', now),
        ),
      );
    }
    final brand = json['brand'];
    final model = json['model'];
    final roomId = json['roomId'];
    final device = RemoteDevice(
      id: id,
      name: name,
      roomId: roomId is String && roomId.isNotEmpty ? roomId : null,
      category: DeviceCategory.fromId(json['category'] as String?),
      brand: brand is String ? brand : null,
      model: model is String ? model : null,
      iconKey: json['iconKey'] is String ? json['iconKey'] as String : 'remote',
      isFavorite: json['isFavorite'] == true,
      gridColumns: gridColumns,
      keySpacing: keySpacing,
      // Popup-Tasten: fehlend/kaputt → leer (tolerant).
      popupEntries: popupEntriesFromJsonList(json['popupEntries']),
      createdAt: _readDate(json, 'createdAt', now),
      updatedAt: _readDate(json, 'updatedAt', now),
    );
    return RemoteWithKeys(device: device, keys: keys);
  }

  MacroWithSteps _macroFromJson(Map<String, dynamic> json, DateTime now) {
    final id = _requireString(json, 'id', 'Makro');
    final name = _requireString(json, 'name', 'Makro „$id“');
    final context = 'Makro „$name“';
    final steps = <MacroStep>[];
    final rawSteps = _readList(json['steps'], 'steps');
    for (var i = 0; i < rawSteps.length; i++) {
      final stepJson = _asMap(rawSteps[i], '$context, Schritt ${i + 1}');
      final stepId = _requireString(stepJson, 'id', '$context, Schritt ${i + 1}');
      final label = _requireString(stepJson, 'label', '$context, Schritt „$stepId“');
      final delay = stepJson['delayMsAfter'];
      steps.add(
        MacroStep(
          id: stepId,
          macroId: id,
          position: i,
          label: label,
          code: _readCode(stepJson['code'], '$context, Schritt „$label“'),
          delayMsAfter: delay is int && delay >= 0 ? delay : 500,
        ),
      );
    }
    final description = json['description'];
    final macro = Macro(
      id: id,
      name: name,
      iconKey: json['iconKey'] is String ? json['iconKey'] as String : 'movie',
      description: description is String ? description : null,
      createdAt: _readDate(json, 'createdAt', now),
      updatedAt: _readDate(json, 'updatedAt', now),
    );
    return MacroWithSteps(macro: macro, steps: steps);
  }
}
