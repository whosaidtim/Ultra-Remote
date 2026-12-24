import 'android_tv_lan_adapter.dart';
import 'avr_adapters.dart';
import 'http_transport.dart';
import 'jellyfin_adapter.dart';
import 'kodi_adapter.dart';
import 'lan_certificate.dart';
import 'lan_device.dart';
import 'lan_stores.dart';
import 'lg_webos_adapter.dart';
import 'panasonic_adapter.dart';
import 'philips_adapter.dart';
import 'plex_adapter.dart';
import 'remote_adapter.dart';
import 'roku_adapter.dart';
import 'samsung_tizen_adapter.dart';
import 'sonos_adapter.dart';
import 'sony_bravia_adapter.dart';
import 'vlc_adapter.dart';

/// Erzeugt den passenden Adapter für ein gespeichertes
/// Smart-Gerät (Routing nach [LanDevice.type]).
///
/// [httpClient] wird pro Adapter erzeugt/übergeben; der
/// Aufrufer besitzt den Adapter (inkl. Schließen).
DeviceRemoteAdapter createSmartAdapter(
  LanDevice device, {
  SmartHttpClient? httpClient,
  LanSecretStore? secrets,
  LanCertificateStore? certStore,
  LanCertificateService? certService,
  LanWebSocketConnector? wsConnector,
  AvrSocketConnector? avrConnector,
}) {
  final http = httpClient ?? IoSmartHttpClient();
  return switch (device.type) {
    LanDeviceType.androidTv ||
    LanDeviceType.googleCast => AndroidTvLanAdapter(
      device: device,
      certStore: certStore ?? SecureLanCertificateStore(),
      certService: certService ?? BasicUtilsLanCertificateService(),
    ),
    LanDeviceType.roku => RokuAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.lgWebOs => LgWebOsAdapter(
      device: device,
      connector: wsConnector,
      secrets: secrets,
    ),
    LanDeviceType.samsungTizen => SamsungTizenAdapter(
      device: device,
      connector: wsConnector,
      secrets: secrets,
    ),
    LanDeviceType.sonyBravia => SonyBraviaAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.philipsJointSpace => PhilipsAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.panasonicViera => PanasonicAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.kodi => KodiAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.jellyfin => JellyfinAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.plex => PlexAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.vlc => VlcAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.sonos => SonosAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.denonMarantz => DenonMarantzAdapter(
      device: device,
      httpClient: http,
      secrets: secrets,
    ),
    LanDeviceType.yamahaYnca => YamahaYncaAdapter(
      device: device,
      socketConnector: avrConnector,
      secrets: secrets,
    ),
    LanDeviceType.onkyoEiscp => OnkyoEiscpAdapter(
      device: device,
      socketConnector: avrConnector,
      secrets: secrets,
    ),
  };
}
