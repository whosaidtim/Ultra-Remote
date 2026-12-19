import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/models/room.dart';
import '../providers/app_providers.dart';
import '../utils/feedback.dart';
import 'common_dialogs.dart';
import 'room_dialog.dart';

/// Öffnet den Raum-Dialog und legt einen Raum an bzw. speichert Änderungen.
Future<Room?> createOrEditRoomFlow(
  BuildContext context,
  WidgetRef ref, {
  Room? existing,
}) async {
  final result = await showRoomDialog(context, existing: existing);
  if (result == null || !context.mounted) return null;
  final repository = ref.read(roomRepositoryProvider);
  try {
    if (existing == null) {
      final room = await repository.createRoom(
        name: result.name,
        iconKey: result.iconKey,
        colorValue: result.colorValue,
      );
      if (context.mounted) {
        showAppSnackBar(context, 'Raum „${room.name}“ angelegt.');
      }
      return room;
    }
    await repository.updateRoom(
      existing.copyWith(
        name: result.name,
        iconKey: result.iconKey,
        colorValue: result.colorValue,
        clearColor: result.colorValue == null,
        updatedAt: DateTime.now(),
      ),
    );
    if (context.mounted) {
      showAppSnackBar(context, 'Raum „${result.name}“ gespeichert.');
    }
    return existing.copyWith(name: result.name, iconKey: result.iconKey, colorValue: result.colorValue);
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
    return null;
  }
}

/// Löscht einen Raum nach Rückfrage. Enthaltene Fernbedienungen bleiben
/// erhalten und erscheinen danach auf dem Startbildschirm.
Future<bool> deleteRoomFlow(
  BuildContext context,
  WidgetRef ref,
  Room room,
) async {
  final confirmed = await showConfirmDialog(
    context,
    title: 'Raum löschen?',
    message: 'Der Raum „${room.name}“ wird gelöscht. Die enthaltenen '
        'Fernbedienungen bleiben erhalten und erscheinen danach direkt auf '
        'dem Startbildschirm.',
  );
  if (!confirmed || !context.mounted) return false;
  await ref.read(roomRepositoryProvider).deleteRoom(room.id);
  if (context.mounted) {
    showAppSnackBar(context, 'Raum „${room.name}“ gelöscht.');
  }
  return true;
}
