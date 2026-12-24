import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lan_device.dart';

/// Persistenz der LAN-Geräte-Metadaten (Name, Host, Raum, Kopplung).
abstract interface class LanDeviceStore {
  Future<List<LanDevice>> loadAll();
  Future<void> upsert(LanDevice device);
  Future<void> deleteById(String id);
}

/// [LanDeviceStore] auf Basis von `shared_preferences` (JSON-Liste).
class SharedPreferencesLanDeviceStore implements LanDeviceStore {
  static const String _key = 'lan_devices_v1';

  final Future<SharedPreferences> Function() _prefsFactory;

  SharedPreferencesLanDeviceStore(
    Future<SharedPreferences> Function() prefsFactory,
  ) : _prefsFactory = prefsFactory;

  @override
  Future<List<LanDevice>> loadAll() async {
    try {
      final prefs = await _prefsFactory();
      final raw = prefs.getStringList(_key) ?? const <String>[];
      final devices = <LanDevice>[];
      for (final entry in raw) {
        try {
          final decoded = jsonDecode(entry);
          if (decoded is Map<String, dynamic>) {
            devices.add(LanDevice.fromJson(decoded));
          }
        } on FormatException {
          // Einzelner kaputter Eintrag wird übersprungen.
        }
      }
      return devices;
    } catch (_) {
      return const <LanDevice>[];
    }
  }

  @override
  Future<void> upsert(LanDevice device) async {
    final devices = await loadAll();
    final index = devices.indexWhere((item) => item.id == device.id);
    if (index >= 0) {
      devices[index] = device;
    } else {
      devices.add(device);
    }
    await _saveAll(devices);
  }

  @override
  Future<void> deleteById(String id) async {
    final devices = await loadAll()
      ..removeWhere((item) => item.id == id);
    await _saveAll(devices);
  }

  Future<void> _saveAll(List<LanDevice> devices) async {
    final prefs = await _prefsFactory();
    await prefs.setStringList(
      _key,
      devices.map((d) => jsonEncode(d.toJson())).toList(),
    );
  }
}

/// In-Memory-[LanDeviceStore] für Tests.
class InMemoryLanDeviceStore implements LanDeviceStore {
  final List<LanDevice> _devices;

  InMemoryLanDeviceStore([List<LanDevice>? initial])
    : _devices = List<LanDevice>.from(initial ?? const <LanDevice>[]);

  @override
  Future<List<LanDevice>> loadAll() async => List<LanDevice>.from(_devices);

  @override
  Future<void> upsert(LanDevice device) async {
    final index = _devices.indexWhere((item) => item.id == device.id);
    if (index >= 0) {
      _devices[index] = device;
    } else {
      _devices.add(device);
    }
  }

  @override
  Future<void> deleteById(String id) async {
    _devices.removeWhere((item) => item.id == id);
  }
}

/// Client-Zertifikat und Schlüssel für die TLS-Kopplung eines
/// LAN-Geräts (PEM-Texte plus RSA-Zahlen für das Pairing-Secret).
class LanClientCertificate {
  final String certPem;
  final String keyPem;
  final BigInt modulus;
  final BigInt exponent;

  const LanClientCertificate({
    required this.certPem,
    required this.keyPem,
    required this.modulus,
    required this.exponent,
  });

  Map<String, Object?> toJson() => <String, Object?>{
    'certPem': certPem,
    'keyPem': keyPem,
    'modulus': modulus.toString(),
    'exponent': exponent.toString(),
  };

  static LanClientCertificate fromJson(Map<String, dynamic> json) {
    return LanClientCertificate(
      certPem: json['certPem'] as String,
      keyPem: json['keyPem'] as String,
      modulus: BigInt.parse(json['modulus'] as String),
      exponent: BigInt.parse(json['exponent'] as String),
    );
  }
}

/// Ablage der Kopplungs-Zertifikate je LAN-Gerät.
abstract interface class LanCertificateStore {
  Future<LanClientCertificate?> load(String deviceId);
  Future<void> save(String deviceId, LanClientCertificate certificate);
  Future<void> delete(String deviceId);
}

/// [LanCertificateStore] im sicheren Speicher
/// (`flutter_secure_storage`, Android-Keystore-verschlüsselt).
class SecureLanCertificateStore implements LanCertificateStore {
  final FlutterSecureStorage _storage;

  SecureLanCertificateStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  String _key(String deviceId) => 'lan_cert_$deviceId';

  @override
  Future<LanClientCertificate?> load(String deviceId) async {
    try {
      final raw = await _storage.read(key: _key(deviceId));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return LanClientCertificate.fromJson(decoded);
      }
    } catch (_) {
      // Kaputter Eintrag wird wie „nicht vorhanden“ behandelt.
    }
    return null;
  }

  @override
  Future<void> save(String deviceId, LanClientCertificate certificate) async {
    await _storage.write(
      key: _key(deviceId),
      value: jsonEncode(certificate.toJson()),
    );
  }

  @override
  Future<void> delete(String deviceId) async {
    await _storage.delete(key: _key(deviceId));
  }
}

/// In-Memory-[LanCertificateStore] für Tests.
class InMemoryLanCertificateStore implements LanCertificateStore {
  final Map<String, LanClientCertificate> _certificates =
      <String, LanClientCertificate>{};

  @override
  Future<LanClientCertificate?> load(String deviceId) async =>
      _certificates[deviceId];

  @override
  Future<void> save(String deviceId, LanClientCertificate certificate) async {
    _certificates[deviceId] = certificate;
  }

  @override
  Future<void> delete(String deviceId) async {
    _certificates.remove(deviceId);
  }
}
