import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/exchange/ultraremote_service.dart';
import '../../backend/models/remote_device.dart';
import '../providers/app_providers.dart';
import '../providers/trash_providers.dart';
import '../utils/export_files.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'common_dialogs.dart';
import 'export_sheet_dialog.dart';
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
    final device = await ref
        .read(remoteRepositoryProvider)
        .createRemote(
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
  await ref
      .read(remoteRepositoryProvider)
      .moveToRoom(remote.id, outcome.roomId);
  if (!context.mounted) return;
  final target = outcome.roomId == null
      ? 'Startbildschirm'
      : rooms.firstWhere((room) => room.id == outcome.roomId).name;
  showAppSnackBar(context, '„${remote.name}“ verschoben nach $target.');
}

/// Verschiebt eine Fernbedienung nach Rückfrage in den Papierkorb
/// (Soft-Delete, kein endgültiges Löschen) und liefert `true`, wenn sie
/// verschoben wurde. Endgültiges Löschen erfolgt nur im Papierkorb.
Future<bool> deleteRemoteFlow(
  BuildContext context,
  WidgetRef ref,
  RemoteDevice remote,
) async {
  final confirmed = await showConfirmDialog(
    context,
    title: 'Fernbedienung löschen?',
    message:
        '„${remote.name}“ und alle ihre Tasten werden in den Papierkorb '
        'verschoben und können dort wiederhergestellt oder endgültig '
        'gelöscht werden. '
        'Makros, die Befehle dieser Fernbedienung enthalten, bleiben erhalten.',
  );
  if (!confirmed || !context.mounted) return false;
  final repository = ref.read(remoteRepositoryProvider);
  await repository.softDeleteRemote(remote.id);
  invalidateTrashProviders(ref);
  if (context.mounted) {
    showAppSnackBar(
      context,
      '„${remote.name}“ in den Papierkorb verschoben.',
      action: SnackBarAction(
        label: 'Rückgängig',
        onPressed: () async {
          try {
            await repository.restoreRemote(remote.id);
          } catch (_) {
            if (context.mounted) {
              showAppSnackBar(
                context,
                'Die Fernbedienung konnte nicht wiederhergestellt werden.',
                error: true,
              );
            }
            return;
          }
          invalidateTrashProviders(ref);
          if (context.mounted) {
            showAppSnackBar(context, '„${remote.name}“ wiederhergestellt.');
          }
        },
      ),
    );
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
    final json = await ref
        .read(exchangeServiceProvider)
        .exportSingleRemoteJson(remote.id);
    final ok = await shareUltraRemoteJson(
      ref,
      json: json,
      fileName:
          '${UltraRemoteService.sanitizeFileName(remote.name)}.ultraremote',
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

enum _RemoteAction { edit, move, export, delete }

/// Zeigt ein Aktionsblatt für eine Fernbedienung (Bearbeiten,
/// Verschieben, Exportieren, Löschen). Anheften läuft über den
/// Stern/Pin auf den Kacheln bzw. das Menü der Fernbedienung.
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
              title: Text(
                remote.name,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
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
              leading: const Icon(Icons.drive_file_move_outlined),
              title: const Text('In Raum verschieben'),
              onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.move),
            ),
            ListTile(
              leading: const Icon(Icons.upload_outlined),
              title: const Text('Exportieren'),
              onTap: () => Navigator.of(sheetContext).pop(_RemoteAction.export),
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
    case _RemoteAction.move:
      await moveRemoteToRoomFlow(context, ref, remote);
    case _RemoteAction.export:
      final data = await ref
          .read(remoteRepositoryProvider)
          .getRemoteWithKeys(remote.id);
      if (!context.mounted) return;
      if (data == null) {
        showAppSnackBar(
          context,
          'Die Fernbedienung konnte nicht geladen werden.',
          error: true,
        );
        return;
      }
      await showExportSheet(
        context,
        onUltraRemote: () async {
          await shareRemoteFlow(context, ref, remote);
        },
        onFlipper: () => exportRemoteAsFlipper(context, data),
      );
    case _RemoteAction.delete:
      await deleteRemoteFlow(context, ref, remote);
  }
}
