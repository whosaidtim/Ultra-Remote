import 'package:flutter/services.dart';

import '../exchange/ultraremote_codec.dart';

/// Eine über Intent empfangene `.ultraremote`-Datei.
class IncomingUltraRemoteFile {
  final String name;
  final String? content;
  final String? error;
  final String? mimeType;

  const IncomingUltraRemoteFile({
    required this.name,
    this.content,
    this.error,
    this.mimeType,
  });

  bool get hasError => error != null;
}

/// Platform-Channel-Client für eingehende und ausgehende `.ultraremote`-Dateien
/// (`de.whosaidtim.ultraremote/files`).
class FileIntentChannel {
  static const String channelName = 'de.whosaidtim.ultraremote/files';

  final MethodChannel _channel;

  FileIntentChannel({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  /// Registriert einen Rückruf, der bei neuen eingehenden Dateien ausgelöst
  /// wird (die Datei wird danach mit [getPendingImport] abgeholt).
  void setIncomingHandler(void Function() onIncoming) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onFileImport') onIncoming();
      return null;
    });
  }

  /// Holt die beim Start (oder zuletzt) empfangene Datei ab.
  Future<IncomingUltraRemoteFile?> getPendingImport() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'getPendingImport',
      );
      if (raw == null) return null;
      return IncomingUltraRemoteFile(
        name: raw['name'] as String? ?? 'import.ultraremote',
        content: raw['content'] as String?,
        error: raw['error'] as String?,
        mimeType: raw['mimeType'] as String?,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Öffnet den Android-Teilen-Dialog für die Datei unter [path].
  Future<bool> shareFile({
    required String path,
    String? title,
    String? mimeType,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('shareFile', <String, dynamic>{
        'path': path,
        'mimeType': mimeType ?? UltraRemoteCodec.mimeType,
        'title': ?title,
      });
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
