import 'package:material_ui/material_ui.dart';

import '../../backend/models/room.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

String _remoteCountLabel(int count) {
  if (count == 0) return 'Leer';
  return count == 1 ? '1 Fernbedienung' : '$count Fernbedienungen';
}

/// Raumkarte für das Raster auf dem Startbildschirm.
class RoomCard extends StatelessWidget {
  final Room room;
  final int remoteCount;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const RoomCard({
    super.key,
    required this.room,
    required this.remoteCount,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = room.colorValue != null ? Color(room.colorValue!) : scheme.tertiary;
    final containerColor = room.colorValue != null
        ? Color(room.colorValue!).withValues(alpha: 0.18)
        : scheme.tertiaryContainer;

    return RepaintBoundary(
      child: Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: containerColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(IconCatalog.roomIcon(room.iconKey), size: 22, color: accent),
                  ),
                  const Spacer(),
                  MenuAnchor(
                    style: const MenuStyle(alignment: AlignmentDirectional.bottomEnd),
                    builder: (context, controller, child) {
                      return IconButton(
                        tooltip: 'Raum-Aktionen',
                        padding: EdgeInsets.zero,
                        icon: Icon(Icons.more_horiz, color: scheme.onSurfaceVariant),
                        onPressed: () {
                          if (controller.isOpen) {
                            controller.close();
                          } else {
                            controller.open();
                          }
                        },
                      );
                    },
                    menuChildren: <Widget>[
                      MenuItemButton(
                        leadingIcon: const Icon(Icons.edit_outlined),
                        onPressed: () {
                          Haptics.tap();
                          onEdit();
                        },
                        child: const Text('Bearbeiten'),
                      ),
                      MenuItemButton(
                        leadingIcon: Icon(Icons.delete_outline, color: scheme.error),
                        onPressed: () {
                          Haptics.tap();
                          onDelete();
                        },
                        child: Text('Löschen', style: TextStyle(color: scheme.error)),
                      ),
                    ],
                  ),
                ],
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  room.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _remoteCountLabel(remoteCount),
                style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}

/// Zeilenansicht eines Raums (für die benutzerdefinierte Reihenfolge).
class RoomTile extends StatelessWidget {
  final Room room;
  final int remoteCount;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final Widget? trailing;

  const RoomTile({
    super.key,
    required this.room,
    required this.remoteCount,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = room.colorValue != null ? Color(room.colorValue!) : scheme.tertiary;
    final containerColor = room.colorValue != null
        ? Color(room.colorValue!).withValues(alpha: 0.18)
        : scheme.tertiaryContainer;
    return RepaintBoundary(
      child: Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: containerColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(IconCatalog.roomIcon(room.iconKey), size: 22, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _remoteCountLabel(remoteCount),
                      style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              MenuAnchor(
                style: const MenuStyle(alignment: AlignmentDirectional.bottomEnd),
                builder: (context, controller, child) {
                  return IconButton(
                    tooltip: 'Raum-Aktionen',
                    icon: Icon(Icons.more_vert, color: scheme.onSurfaceVariant),
                    onPressed: () {
                      if (controller.isOpen) {
                        controller.close();
                      } else {
                        controller.open();
                      }
                    },
                  );
                },
                menuChildren: <Widget>[
                  MenuItemButton(
                    onPressed: () {
                      Haptics.tap();
                      onEdit();
                    },
                    child: const Text('Bearbeiten'),
                  ),
                  MenuItemButton(
                    onPressed: () {
                      Haptics.tap();
                      onDelete();
                    },
                    child: Text('Löschen', style: TextStyle(color: scheme.error)),
                  ),
                ],
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    ),
    );
  }
}
