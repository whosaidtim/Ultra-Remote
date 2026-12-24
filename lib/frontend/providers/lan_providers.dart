import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../backend/lan/android_tv_lan_adapter.dart';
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

/// Client-Zertifikate für die TLS-Kopplung erzeugen.
final lanCertificateServiceProvider = Provider<LanCertificateService>(
  (ref) => BasicUtilsLanCertificateService(),
);

/// mDNS-Gerätesuche (Android TV Remote v2 + Google Cast),
/// rein in Dart über `multicast_dns` (kein natives Plugin).
final lanDiscoveryServiceProvider = Provider<LanDiscoveryService>(
  (ref) => MulticastDnsLanDiscoveryService(),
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

/// Smart-Adapter je gespeichertem Gerät (wird beim Verlassen der
/// Fernbedienung geschlossen).
final lanAdapterProvider = Provider.family<AndroidTvLanAdapter, String>((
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
  final adapter = AndroidTvLanAdapter(
    device: device,
    certStore: ref.watch(lanCertificateStoreProvider),
    certService: ref.watch(lanCertificateServiceProvider),
  );
  ref.onDispose(adapter.dispose);
  return adapter;
});
