import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'lan_device.dart';

/// Antwort einer HTTP-Anfrage an ein Smart-Gerät.
class SmartHttpResponse {
  final int statusCode;
  final String body;

  const SmartHttpResponse(this.statusCode, this.body);
}

/// HTTP-Transport für die Netzwerk-Adapter (testbar mockbar).
abstract interface class SmartHttpClient {
  Future<SmartHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  });

  Future<SmartHttpResponse> post(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  });

  /// PUT für Geräte-APIs, die ausdrückliche PUTs erwarten
  /// (z. B. Philips JointSpace).
  Future<SmartHttpResponse> put(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  });

  Future<void> close();
}

/// [SmartHttpClient] auf Basis von `dart:io` (`HttpClient`) –
/// keine zusätzliche Abhängigkeit.
class IoSmartHttpClient implements SmartHttpClient {
  final HttpClient _client;
  final Duration timeout;

  IoSmartHttpClient({HttpClient? client, this.timeout = const Duration(seconds: 8)})
    : _client = client ?? HttpClient();

  Future<SmartHttpResponse> _send(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
    String? contentType,
  ) async {
    try {
      final request = await _client.openUrl(method, uri).timeout(timeout);
      headers.forEach((key, value) => request.headers.set(key, value));
      if (contentType != null) {
        request.headers.contentType = ContentType.parse(contentType);
      }
      if (body != null) request.add(utf8.encode(body));
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      return SmartHttpResponse(response.statusCode, text);
    } on LanRemoteException {
      rethrow;
    } catch (_) {
      throw const LanRemoteException(
        'Gerät nicht erreichbar. Bitte prüfen, ob es eingeschaltet '
        'und im selben Netzwerk ist.',
      );
    }
  }

  @override
  Future<SmartHttpResponse> get(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
  }) => _send('GET', uri, headers, null, null);

  @override
  Future<SmartHttpResponse> post(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) => _send('POST', uri, headers, body, contentType);

  @override
  Future<SmartHttpResponse> put(
    Uri uri, {
    Map<String, String> headers = const <String, String>{},
    String? body,
    String? contentType,
  }) => _send('PUT', uri, headers, body, contentType);

  @override
  Future<void> close() async {
    _client.close(force: true);
  }
}

/// Wirft eine verständliche deutsche Meldung für fehlgeschlagene
/// HTTP-Antworten (401/403 = Token/Kopplung prüfen, sonst Fehler).
void ensureSmartHttpOk(SmartHttpResponse response, String deviceName) {
  if (response.statusCode == 401 || response.statusCode == 403) {
    throw LanRemoteException(
      'Zugriff auf „$deviceName“ abgelehnt. Bitte Zugangsdaten oder '
      'Kopplung erneut hinterlegen (Token abgelaufen?).',
    );
  }
  if (response.statusCode == 404) {
    throw LanRemoteException(
      'Dienst auf „$deviceName“ nicht gefunden (Modell/Port prüfen).',
    );
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw LanRemoteException(
      '„$deviceName“ meldet einen Fehler (HTTP ${response.statusCode}).',
    );
  }
}

/// Basic-Auth-Kopf für Geräte mit Benutzer/Passwort.
String basicAuthHeader(String username, String password) {
  return 'Basic ${base64Encode(utf8.encode('$username:$password'))}';
}

// ---------------------------------------------------------------------
// WebSocket (LG webOS, Samsung Tizen)
// ---------------------------------------------------------------------

/// Schlanke WebSocket-Verbindung für die Smart-Adapter.
abstract interface class LanWebSocket {
  Stream<dynamic> get stream;
  void add(String data);
  Future<void> close();
}

/// [LanWebSocket] auf Basis von `dart:io` (`WebSocket.connect`).
class IoLanWebSocket implements LanWebSocket {
  final WebSocket _socket;

  IoLanWebSocket(this._socket);

  /// Verbindet sich (auch mit `wss:` und selbstsigniertem
  /// Zertifikat, falls [acceptBadCertificate] gesetzt ist).
  static Future<IoLanWebSocket> connect(
    Uri uri, {
    Map<String, String>? headers,
    bool acceptBadCertificate = false,
  }) async {
    try {
      final client = HttpClient();
      if (acceptBadCertificate) {
        client.badCertificateCallback = (_, _, _) => true;
      }
      final socket = await WebSocket.connect(
        uri.toString(),
        headers: headers,
        customClient: client,
      ).timeout(const Duration(seconds: 10));
      return IoLanWebSocket(socket);
    } catch (_) {
      throw const LanRemoteException(
        'WebSocket-Verbindung fehlgeschlagen. Bitte prüfen, ob das '
        'Gerät eingeschaltet und im selben Netzwerk ist.',
      );
    }
  }

  @override
  Stream<dynamic> get stream => _socket;

  @override
  void add(String data) => _socket.add(data);

  @override
  Future<void> close() async {
    await _socket.close();
  }
}

/// Erzeugt eine [LanWebSocket]-Verbindung (Injektion für Tests).
typedef LanWebSocketConnector =
    Future<LanWebSocket> Function(
      Uri uri, {
      Map<String, String>? headers,
      bool acceptBadCertificate,
    });

LanWebSocketConnector get defaultLanWebSocketConnector =>
    IoLanWebSocket.connect;
