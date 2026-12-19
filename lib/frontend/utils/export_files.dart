import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../providers/app_providers.dart';

/// Schreibt [json] in den Cache-Unterordner `shared` (FileProvider-Pfad
/// `shared/` der App) und liefert die Datei zurück.
Future<File> writeShareFile(String json, String fileName) async {
  final tempDir = await getTemporaryDirectory();
  final shareDir = Directory(p.join(tempDir.path, 'shared'));
  await shareDir.create(recursive: true);
  final file = File(p.join(shareDir.path, fileName));
  await file.writeAsString(json, flush: true);
  return file;
}

/// Schreibt eine `.ultraremote`-Datei und öffnet den Teilen-Dialog.
///
/// Liefert `false`, wenn Teilen auf diesem Gerät nicht verfügbar ist.
Future<bool> shareUltraRemoteJson(
  WidgetRef ref, {
  required String json,
  required String fileName,
  String? title,
}) async {
  final file = await writeShareFile(json, fileName);
  return ref.read(fileIntentChannelProvider).shareFile(
        path: file.path,
        title: title ?? 'Ultra Remote teilen',
      );
}
