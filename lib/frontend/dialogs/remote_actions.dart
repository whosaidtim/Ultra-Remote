import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../backend/models/remote_device.dart';
import '../providers/app_providers.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'common_dialogs.dart';
import 'remote_dialog.dart';
import 'room_picker_dialog.dart';

/// Öffnet den Dialog „Neue Fernbedienung“ und legt sie anschließend an.
///
/// Mit [openAfterCreate] wird direkt die Fernbedienungs-Ansicht geöffnet.
Future<RemoteDevice?> createRemoteFlow(
  BuildContext context,
  WidgetRef ref, {
  String? roomId,
  bool openAfterCreate = true,
}) async {
  final rooms = await ref.read(roomRepositoryProvider).getRooms();
  if (!context.mounted) return null;
  final result = await showRemoteDialog(
    context,
    rooms: rooms,
    initialRoomId: roomId,
  );
  if (result == null || !context.mounted) return null;
  try {
    final device = await ref.read(remoteRepositoryProvider).createRemote(
          name: result.name,
          category: result.category,
          iconKey: result.iconKey,
          brand: result.brand,
          model: result.model,
          roomId: result.roomId,
          isFavorite: result.isFavorite,
        );
    if (!context.mounted) return device;
    showAppSnackBar(context, 'Fernbedienung „${device.name}“ angelegt.');
    if (openAfterCreate) context.push('/remote/${device.id}');
    return device;
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
    return null;
  }
}

/// Öffnet den Bearbeiten-Dialog und speichert die Änderungen.
Future<bool> editRemoteFlow(
  BuildContext context,
  WidgetRef ref,
  RemoteDevice remote,
) async {
  final rooms = await ref.read(roomRepositoryProvider).getRooms();
  if (!context.mounted) return false;
  final result = await showRemoteDialog(
    context,
    existing: remote,
    rooms: rooms,
  );
  if (result == null || !context.mounted) return false;
  try {
    final updated = remote.copyWith(
      name: result.name,
      category: result.category,
      iconKey: result.iconKey,
      brand: result.brand,
      clearBrand: result.brand == null,
      model: result.model,
      clearModel: result.model == null,
      roomId: result.roomId,
      clearRoom: result.roomId == null,
      isFavorite: result.isFavorite,
      updatedAt: DateTime.now(),
    );
    await ref.read(remoteRepositoryProvider).updateRemote(updated);
    if (context.mounted) {
      showAppSnackBar(context, 'Änderungen gespeichert.');
    }
    return true;
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
    return false;
  }
}

/// Fragt nach einem Raum und verschiebt die Fernbedienung dorthin.
Future<void> moveRemoteToRoomFlow(
  BuildContext context,
  WidgetRef ref,
  RemoteDevice remote,
) async {
  final rooms = await ref.read(roomRepositoryProvider).getRooms();
  if (!context.mounted) return;
  final outcome = await showRoomPickerDialog(
    context,
    rooms: rooms,
    currentRoomId: remote.roomId,
  );
  if (outcome == null || !context.mounted) return;
  await ref.read(remoteRepositoryProvider).moveToRoom(remote.id, outcome.roomId);
  if (!context.mounted) return;
  final target = outcome.roomId == null
      ? 'Startbildschirm'
      : rooms.firstWhere((room) => room.id == outcome.roomId).name;
  showAppSnackBar(context, '„${remote.name}“ verschoben nach $target.');
}

/// Löscht eine Fernbedienung nach Rückfrage.
Future<bool> deleteRemoteFlow(
  BuildContext context,
  WidgetRef ref,
  RemoteDevice remote,
) async {
  final confirmed = await showConfirmDialog(
    context,
    title: 'Fernbedienung löschen?',
    message: '„${remote.name}“ und alle ihre Tasten werden endgültig gelöscht. '
        'Makros, die Befehle dieser Fernbedienung enthalten, bleiben erhalten.',
  );
  if (!confirmed || !context.mounted) return false;
  await ref.read(remoteRepositoryProvider).deleteRemote(remote.id);
  if (context.mounted) {
    showAppSnackBar(context, '„${remote.name}“ gelöscht.');
  }
  return true;
}

/// Schreibt eine `.ultraremote`-Datei in den Cache und öffnet den
/// Android-Teilen-Dialog.
Future<void> shareRemoteFlow(
  BuildContext context,
  WidgetRef ref,
  RemoteDevice remote,
) async {
  try {
    final json = await ref.read(exchangeServiceProvider).exportSingleRemoteJson(remote.id);
    final tempDir = await getTemporaryDirectory();
    final shareDir = Directory(p.join(tempDir.path, 'shared'));
    await shareDir.create(recursive: true);
    final file = File(
      p.join(shareDir.path, '${_fileNameFor(remote.name)}.ultraremote'),
    );
    await file.writeAsString(json, flush: true);
    final ok = await ref.read(fileIntentChannelProvider).shareFile(
          path: file.path,
          title: '${remote.name} teilen',
        );
    if (!ok && context.mounted) {
      showAppSnackBar(
        context,
        'Teilen ist auf diesem Gerät nicht verfügbar.',
        error: true,
      );
    }
  } catch (error) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Fernbedienung konnte nicht geteilt werden.',
        error: true,
      );
    }
  }
}

String _fileNameFor(String name) {
  var cleaned = name
      .trim()
      .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '')
      .replaceAll(RegExp(r'\s+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (cleaned.isEmpty) cleaned = 'fernbedienung';
  if (cleaned.length > 60) cleaned = cleaned.substring(0, 60);
  return cleaned;
}

enum _RemoteAction { edit, favorite, move, share, delete }

/// Zeigt ein Aktionsblatt für eine Fernbedienung (Bearbeiten, Anheften,
/// Verschieben, Teilen, Löschen).
Future<void> showRemoteActionsSheet(
  BuildContext context,
  WidgetRef ref,
  RemoteDevice remote, {
  bool showEdit = true,
}) async {
  Haptics.tap();
  final action = await showModalBottomSheet<_RemoteAction>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  IconCatalog.deviceIcon(remote.iconKey),
                  color: scheme.onSecondaryContainer,
                ),
              ),
              title: Text(remote.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(remote.category.label),
            ),
            const Divider(),
            if (showEdit)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Bearbeiten'),
                onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.edit),
              ),
            ListTile(
              leading: Icon(remote.isFavorite ? Icons.push_pin : Icons.push_pin_outlined),
              title: Text(remote.isFavorite ? 'Anheftung lösen' : 'Oben anheften'),
              onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.favorite),
            ),
            ListTile(
              leading: const Icon(Icons.drive_file_move_outlined),
              title: const Text('In Raum verschieben'),
              onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.move),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Teilen (.ultraremote)'),
              onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.share),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: scheme.error),
              title: Text('Löschen', style: TextStyle(color: scheme.error)),
              onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.delete),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _RemoteAction.edit:
      await editRemoteFlow(context, ref, remote);
    case _RemoteAction.favorite:
      final repository = ref.read(remoteRepositoryProvider);
      await repository.setFavorite(remote.id, !remote.isFavorite);
      if (context.mounted) {
        showAppSnackBar(
          context,
          remote.isFavorite
              ? 'Anheftung von „${remote.name}“ gelöst.'
              : '„${remote.name}“ oben angeheftet.',
        );
      }
    case _RemoteAction.move:
      await moveRemoteToRoomFlow(context, ref, remote);
    case _RemoteAction.share:
      await shareRemoteFlow(context, ref, remote);
    case _RemoteAction.delete:
      await deleteRemoteFlow(context, ref, remote);
  }
}
