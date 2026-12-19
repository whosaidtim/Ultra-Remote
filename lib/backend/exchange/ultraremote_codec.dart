import 'dart:convert';

import '../models/ir_code.dart';
import '../models/ir_key.dart';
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
/// Aufbau (Version 1):
/// ```json
/// {
///   "format": "ultraremote",
///   "version": 1,
///   "app": "Ultra Remote",
///   "exportedAt": "2026-12-19T12:00:00.000Z",
///   "scope": "full",
///   "rooms": [...],
///   "remotes": [ { ..., "keys": [ { ..., "code": {...} } ] } ],
///   "macros": [ { ..., "steps": [...] } ]
/// }
/// ```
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
      'remotes': package.remotes.map(_remoteToJson).toList(),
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
    if (version > currentVersion) {
      throw UltraRemoteFormatException(
        'Die Datei wurde mit einer neueren Version von Ultra Remote erstellt '
        '(Version $version). Diese App unterstützt Version $currentVersion.',
      );
    }
    if (version < 1) {
      throw UltraRemoteFormatException(
        'Die Versionsangabe $version ist ungültig.',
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

  Map<String, dynamic> _remoteToJson(RemoteWithKeys remote) {
    final d = remote.device;
    return <String, dynamic>{
      'id': d.id,
      'name': d.name,
      'roomId': d.roomId,
      'category': d.category.id,
      'brand': d.brand,
      'model': d.model,
      'iconKey': d.iconKey,
      'isFavorite': d.isFavorite,
      'createdAt': d.createdAt.toUtc().toIso8601String(),
      'updatedAt': d.updatedAt.toUtc().toIso8601String(),
      'keys': <Map<String, dynamic>>[
        for (var i = 0; i < remote.keys.length; i++)
          <String, dynamic>{
            'id': remote.keys[i].id,
            'label': remote.keys[i].label,
            'iconKey': remote.keys[i].iconKey,
            'position': i,
            'code': remote.keys[i].code.toJson(),
            'createdAt': remote.keys[i].createdAt.toUtc().toIso8601String(),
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
    final keys = <IrKey>[];
    final rawKeys = _readList(json['keys'], 'keys');
    for (var i = 0; i < rawKeys.length; i++) {
      final keyJson = _asMap(rawKeys[i], '$context, Taste ${i + 1}');
      final keyId = _requireString(keyJson, 'id', '$context, Taste ${i + 1}');
      final label = _requireString(keyJson, 'label', '$context, Taste „$keyId“');
      final keyContext = '$context, Taste „$label“';
      keys.add(
        IrKey(
          id: keyId,
          remoteId: id,
          label: label,
          iconKey: keyJson['iconKey'] is String ? keyJson['iconKey'] as String : null,
          position: i,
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
