import 'package:material_ui/material_ui.dart';

import '../../backend/models/room.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Ergebnis der Raumauswahl. `roomId == null` bedeutet „Startbildschirm“.
class RoomPickerOutcome {
  final String? roomId;

  const RoomPickerOutcome(this.roomId);
}

/// Fragt, in welchen Raum eine Fernbedienung verschoben werden soll.
/// Liefert `null`, wenn abgebrochen wurde.
Future<RoomPickerOutcome?> showRoomPickerDialog(
  BuildContext context, {
  required List<Room> rooms,
  required String? currentRoomId,
  String title = 'In Raum verschieben',
}) {
  return showDialog<RoomPickerOutcome>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      Widget tile({required String? roomId, required String label, required IconData icon}) {
        final selected = roomId == currentRoomId;
        return ListTile(
          leading: Icon(icon, color: selected ? scheme.primary : null),
          title: Text(label),
          trailing: selected ? Icon(Icons.check_circle, color: scheme.primary) : null,
          onTap: () {
            Haptics.tap();
            Navigator.of(context).pop(RoomPickerOutcome(roomId));
          },
        );
      }

      return AlertDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        content: SizedBox(
          width: 380,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                tile(
                  roomId: null,
                  label: 'Startbildschirm (kein Raum)',
                  icon: Icons.home_outlined,
                ),
                for (final room in rooms)
                  tile(
                    roomId: room.id,
                    label: room.name,
                    icon: IconCatalog.roomIcon(room.iconKey),
                  ),
                if (rooms.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Es gibt noch keine Räume. Lege zuerst auf dem Startbildschirm einen Raum an.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
        ],
      );
    },
  );
}
