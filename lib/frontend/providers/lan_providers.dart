import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../backend/lan/remote_adapter.dart';
import '../../backend/lan/smart_adapter_factory.dart';
import '../../backend/lan/lan_certificate.dart';
import '../../backend/lan/lan_device.dart';
import '../../backend/lan/lan_discovery.dart';
import '../../backend/lan/lan_stores.dart';
import '../../backend/platform/lan_speech.dart';

/// Persistenz der Smart-Geräte (Metadaten in `shared_preferences`).
final lanDeviceStoreProvider = Provider<LanDeviceStore>(
  (ref) => SharedPreferencesLanDeviceStore(
    () => SharedPreferences.getInstance(),
  ),
);

/// Zertifikat-Speicher (verschlüsselt über den Android-Keystore).
final lanCertificateStoreProvider = Provider<LanCertificateStore>(
  (ref) => SecureLanCertificateStore(const FlutterSecureStorage()),
);

/// Geheimwerte je Gerät (Tokens, client-keys, PSKs,
/// Zugangsdaten) im sicheren Speicher.
final lanSecretStoreProvider = Provider<LanSecretStore>(
  (ref) => SecureLanSecretStore(),
);

/// Client-Zertifikate für die TLS-Kopplung erzeugen.
final lanCertificateServiceProvider = Provider<LanCertificateService>(
  (ref) => BasicUtilsLanCertificateService(),
);

/// Gerätesuche aus mDNS und SSDP kombiniert (rein in Dart,
/// kein natives Plugin).
final lanDiscoveryServiceProvider = Provider<LanDiscoveryService>(
  (ref) => CompositeLanDiscoveryService(<LanDiscoveryService>[
    MulticastDnsLanDiscoveryService(),
    SsdpLanDiscoveryService(),
  ]),
);

/// Port-Scan-Fallback, wenn mDNS/SSDP nichts finden.
final lanPortScanServiceProvider = Provider<LanDiscoveryService>(
  (ref) => PortScanLanDiscoveryService(),
);

/// Lokale Spracherkennung für die Mikrofon-Taste.
final lanSpeechServiceProvider = Provider<LanSpeechService>(
  (ref) => SpeechToTextLanSpeechService(),
);

/// Gespeicherte Smart-Fernbedienungen inkl. Schreibzugriff.
class LanDevicesController extends AsyncNotifier<List<LanDevice>> {
  @override
  Future<List<LanDevice>> build() =>
      ref.watch(lanDeviceStoreProvider).loadAll();

  LanDeviceStore get _store => ref.read(lanDeviceStoreProvider);

  Future<void> upsert(LanDevice device) async {
    await _store.upsert(device);
    state = AsyncData(await _store.loadAll());
  }

  Future<void> deleteById(String id) async {
    await _store.deleteById(id);
    state = AsyncData(await _store.loadAll());
  }

  Future<void> assignRoom(String id, String? roomId) async {
    final devices = state.value ?? const <LanDevice>[];
    for (final device in devices) {
      if (device.id == id) {
        await _store.upsert(device.copyWith(roomId: roomId, clearRoom: roomId == null));
      }
    }
    state = AsyncData(await _store.loadAll());
  }

  Future<void> reload() async {
    state = const AsyncLoading();
    state = AsyncData(await _store.loadAll());
  }
}

final lanDevicesProvider =
    AsyncNotifierProvider<LanDevicesController, List<LanDevice>>(
      LanDevicesController.new,
    );

/// Adapter je gespeichertem Gerät nach Plattform (wird beim
/// Verlassen der Fernbedienung geschlossen).
final lanAdapterProvider = Provider.family<DeviceRemoteAdapter, String>((
  ref,
  deviceId,
) {
  final devices = ref.watch(lanDevicesProvider).value ?? const <LanDevice>[];
  LanDevice? device;
  for (final candidate in devices) {
    if (candidate.id == deviceId) {
      device = candidate;
      break;
    }
  }
  if (device == null) {
    throw StateError('Smart-Fernbedienung $deviceId nicht gefunden.');
  }
  final adapter = createSmartAdapter(
    device,
    secrets: ref.watch(lanSecretStoreProvider),
    certStore: ref.watch(lanCertificateStoreProvider),
    certService: ref.watch(lanCertificateServiceProvider),
  );
  ref.onDispose(adapter.dispose);
  return adapter;
});
