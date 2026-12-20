import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart'
    show SliverConstraints, SliverGridGeometry, SliverGridLayout;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/exchange/ultraremote_service.dart';
import '../../../backend/flipper/flipper_signal_converter.dart';
import '../../../backend/models/ir_key.dart';
import '../../../backend/models/remote_device.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/signal_editor_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/remote_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ir_button_tile.dart';

/// Ansicht einer Fernbedienung: Tastenraster mit haptischem Feedback,
/// Senden per Fingertipp und Bearbeiten per Langdruck.
class RemoteScreen extends ConsumerWidget {
  /// Exportiert die Fernbedienung als Flipper-`.ir`-Datei: Icons werden
  /// darin zu Textnamen (jede Taste nutzt ihr Label als Namen), das Raster
  /// bestimmt die Reihenfolge. Nicht umwandelbare Tasten (z. B. Pronto)
  /// werden übersprungen und in der Rückmeldung gezählt.
  Future<void> _exportFlipper(
    BuildContext context,
    RemoteWithKeys remote,
  ) async {
    Haptics.tap();
    final result = FlipperSignalConverter.remoteToIrFileContent(remote);
    if (result.exportedCount == 0) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Keine Taste dieser Fernbedienung lässt sich in eine Flipper-Datei umwandeln.',
          error: true,
        );
      }
      return;
    }
    final fileName =
        '${UltraRemoteService.sanitizeFileName(remote.device.name)}.ir';
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Flipper-Datei speichern',
        fileName: fileName,
        bytes: Uint8List.fromList(utf8.encode(result.content)),
        mimeType: 'text/plain',
      );
      if (uri == null || !context.mounted) return;
      final skipped = result.skippedCount == 0
          ? ''
          : ' ${result.skippedCount} ${result.skippedCount == 1 ? 'Taste wurde' : 'Tasten wurden'} nicht unterstützt und übersprungen.';
      showAppSnackBar(
        context,
        'Flipper-Datei mit ${result.exportedCount} ${result.exportedCount == 1 ? 'Taste' : 'Tasten'} gespeichert.$skipped',
      );
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Die Flipper-Datei konnte nicht gespeichert werden.',
          error: true,
        );
      }
    }
  }

  final String remoteId;

  const RemoteScreen({super.key, required this.remoteId});

  Future<void> _pressKey(BuildContext context, WidgetRef ref, IrKey key) async {
    Haptics.tap();
    final outcome = await ref.read(irSendServiceProvider).sendCode(key.code);
    if (!context.mounted) return;
    showSendOutcome(context, outcome);
  }

  Future<void> _openSignalEditor(
    BuildContext context,
    WidgetRef ref, {
    IrKey? existing,
  }) async {
    final repository = ref.read(remoteRepositoryProvider);
    final result = await showSignalEditorDialog(
      context,
      initialLabel: existing?.label,
      initialIconKey: existing?.iconKey,
      initialCode: existing?.code,
      title: existing == null ? 'Neue Taste' : 'Taste bearbeiten',
    );
    if (result == null || !context.mounted) return;
    try {
      if (existing == null) {
        await repository.addKey(
          remoteId: remoteId,
          label: result.label,
          iconKey: result.iconKey,
          code: result.code,
        );
        if (context.mounted) {
          showAppSnackBar(context, 'Taste „${result.label}“ hinzugefügt.');
        }
      } else {
        await repository.updateKey(
          existing.copyWith(
            label: result.label,
            iconKey: result.iconKey,
            clearIcon: result.iconKey == null,
            code: result.code,
          ),
        );
        if (context.mounted) {
          showAppSnackBar(context, 'Taste „${result.label}“ gespeichert.');
        }
      }
    } on ArgumentError catch (error) {
      if (context.mounted) {
        showAppSnackBar(context, '${error.message}', error: true);
      }
    }
  }

  Future<void> _showKeyActions(
    BuildContext context,
    WidgetRef ref,
    IrKey key,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              title: Text(
                key.label,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Tippen zum Senden · Langdruck für Optionen'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Taste bearbeiten'),
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: scheme.error),
              title: Text(
                'Taste löschen',
                style: TextStyle(color: scheme.error),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _openSignalEditor(context, ref, existing: key);
    } else if (action == 'delete') {
      await ref.read(remoteRepositoryProvider).deleteKey(key.id);
      if (context.mounted) {
        showAppSnackBar(context, 'Taste „${key.label}“ gelöscht.');
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remoteAsync = ref.watch(remoteWithKeysProvider(remoteId));
    final data = remoteAsync.value;
    final scheme = Theme.of(context).colorScheme;

    if (remoteAsync.isLoading && data == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (data == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Fernbedienung')),
        body: EmptyState(
          icon: Icons.search_off,
          title: 'Fernbedienung nicht gefunden',
          message:
              'Diese Fernbedienung existiert nicht mehr oder wurde gelöscht.',
          action: FilledButton(
            onPressed: () => context.pop(),
            child: const Text('Zurück'),
          ),
        ),
      );
    }

    final device = data.device;
    final keys = data.keys;
    // Echtes Raster aus dem Modell (Spaltenzahl + Position/Spans je Taste);
    // überlappende/unvollständige Layouts werden defensiv aufgelöst.
    final columns = _effectiveGridColumns(device.gridColumns);
    final placements = _resolveKeyPlacements(keys, columns);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(device.name, overflow: TextOverflow.ellipsis),
            Text(
              _subtitle(device),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: device.isFavorite ? 'Anheftung lösen' : 'Oben anheften',
            onPressed: () {
              Haptics.tap();
              ref
                  .read(remoteRepositoryProvider)
                  .setFavorite(device.id, !device.isFavorite);
            },
            icon: Icon(
              device.isFavorite ? Icons.push_pin : Icons.push_pin_outlined,
              color: device.isFavorite ? scheme.primary : null,
            ),
          ),
          MenuAnchor(
            style: const MenuStyle(alignment: AlignmentDirectional.bottomEnd),
            builder: (context, controller, child) {
              return IconButton(
                tooltip: 'Aktionen',
                icon: const Icon(Icons.more_vert),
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
                onPressed: () async {
                  Haptics.tap();
                  await editRemoteFlow(context, ref, device);
                },
                child: const Text('Details bearbeiten'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.tune),
                onPressed: () {
                  Haptics.tap();
                  if (context.mounted) context.push('/remote-editor/$remoteId');
                },
                child: const Text('Tasten verwalten'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.drive_file_move_outlined),
                onPressed: () async {
                  Haptics.tap();
                  await moveRemoteToRoomFlow(context, ref, device);
                },
                child: const Text('In Raum verschieben'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.share_outlined),
                onPressed: () async {
                  Haptics.tap();
                  await shareRemoteFlow(context, ref, device);
                },
                child: const Text('Teilen (.ultraremote)'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.memory),
                onPressed: () => _exportFlipper(context, data),
                child: const Text('Als Flipper-.ir exportieren'),
              ),
              MenuItemButton(
                leadingIcon: Icon(Icons.delete_outline, color: scheme.error),
                onPressed: () async {
                  Haptics.tap();
                  final deleted = await deleteRemoteFlow(context, ref, device);
                  if (deleted && context.mounted) context.pop();
                },
                child: Text('Löschen', style: TextStyle(color: scheme.error)),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_key',
        onPressed: () {
          Haptics.press();
          _openSignalEditor(context, ref);
        },
        icon: const Icon(Icons.add),
        label: const Text('Taste'),
      ),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          if (keys.isEmpty)
            Expanded(
              child: EmptyState(
                icon: Icons.touch_app_outlined,
                title: 'Noch keine Tasten',
                message: 'Lege die erste Taste an – per Protokoll (z. B. NEC), Pronto-HEX oder Raw-Timings. Du kannst jedes Signal vor dem Speichern testen.',
                action: FilledButton.icon(
                  onPressed: () {
                    Haptics.press();
                    _openSignalEditor(context, ref);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Erste Taste anlegen'),
                ),
              ),
            )
          else
            Expanded(
              // Lazy SliverGrid mit eigenem Delegate: jede Taste sitzt an
              // ihrer gespeicherten Zelle und überspannt ggf. mehrere
              // Zeilen/Spalten; leere Zellen bleiben leer.
              child: CustomScrollView(
                slivers: <Widget>[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 110),
                    sliver: SliverGrid.builder(
                      gridDelegate: _WysiwygGridDelegate(
                        placements: placements,
                        columns: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.02,
                      ),
                      itemCount: placements.length,
                      itemBuilder: (context, index) {
                        final key = placements[index].key;
                        return IrButtonTile(
                          key: ValueKey<String>('ir-key-${key.id}'),
                          label: key.label,
                          iconKey: key.iconKey,
                          accent: key.iconKey == 'power',
                          colorValue: key.colorValue,
                          buttonShape: key.buttonShape,
                          onTap: () => _pressKey(context, ref, key),
                          onLongPress: () {
                            Haptics.press();
                            _showKeyActions(context, ref, key);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _subtitle(RemoteDevice device) {
    final parts = <String>[device.category.label];
    if (device.brand != null && device.brand!.isNotEmpty) {
      parts.add(device.brand!);
    }
    if (device.model != null && device.model!.isNotEmpty) {
      parts.add(device.model!);
    }
    return parts.join(' · ');
  }
}

/// Effektive Spaltenzahl des Rasters: ungültige Werte (≤ 0) fallen auf den
/// Standard 4 zurück, übermäßige Werte werden gedeckelt.
int _effectiveGridColumns(int raw) {
  if (raw <= 0) return 4;
  return raw > 12 ? 12 : raw;
}

/// Eine Taste mit aufgelöster Rasterposition (nach Fallback-Auflösung).
class _PlacedKey {
  final IrKey key;
  final int row;
  final int column;
  final int colSpan;
  final int rowSpan;

  const _PlacedKey({
    required this.key,
    required this.row,
    required this.column,
    required this.colSpan,
    required this.rowSpan,
  });

  @override
  bool operator ==(Object other) =>
      other is _PlacedKey &&
      other.key.id == key.id &&
      other.row == row &&
      other.column == column &&
      other.colSpan == colSpan &&
      other.rowSpan == rowSpan;

  @override
  int get hashCode => Object.hash(key.id, row, column, colSpan, rowSpan);
}

int _normalizedSpan(int raw, int max) {
  if (raw < 1) return 1;
  return raw > max ? max : raw;
}

bool _cellsFree(
  Set<int> occupied,
  int columns,
  int row,
  int column,
  int colSpan,
  int rowSpan,
) {
  for (var r = row; r < row + rowSpan; r++) {
    for (var c = column; c < column + colSpan; c++) {
      if (occupied.contains(r * columns + c)) return false;
    }
  }
  return true;
}

/// Erste freie Zelle in zeilenweiser Reihenfolge, in der eine Taste mit den
/// gegebenen Spans komplett Platz findet.
(int, int) _findFreeCell(
  Set<int> occupied,
  int columns,
  int colSpan,
  int rowSpan,
) {
  for (var row = 0; ; row++) {
    for (var column = 0; column + colSpan <= columns; column++) {
      if (_cellsFree(occupied, columns, row, column, colSpan, rowSpan)) {
        return (row, column);
      }
    }
  }
}

/// Löst die gespeicherten Positionen aller Tasten zu einer überlappungsfreien
/// Belegung auf, sortiert nach Zeile/Spalte (für das SliverGrid).
///
/// Die gespeicherte Zelle wird übernommen, wenn sie im Raster liegt und kein
/// bereits belegtes Feld schneidet. Sonst (Alt-Daten mit Standardwerten wie
/// Zeile/Spalte 0/0 bei mehreren Tasten, ungültige Koordinaten oder
/// Überlappungen) folgt die Taste sequenziell der ersten freien Zelle – so
/// stapeln sich Tasten nie und keine Taste geht verloren.
List<_PlacedKey> _resolveKeyPlacements(List<IrKey> keys, int columns) {
  final occupied = <int>{};
  final placements = <_PlacedKey>[];
  for (final key in keys) {
    final colSpan = _normalizedSpan(key.colSpan, columns);
    final rowSpan = _normalizedSpan(key.rowSpan, 24);
    final row = key.gridRow;
    final column = key.gridColumn;
    final storedUsable =
        row >= 0 &&
        column >= 0 &&
        column + colSpan <= columns &&
        _cellsFree(occupied, columns, row, column, colSpan, rowSpan);
    final int placementRow;
    final int placementColumn;
    if (storedUsable) {
      placementRow = row;
      placementColumn = column;
    } else {
      final (freeRow, freeColumn) = _findFreeCell(
        occupied,
        columns,
        colSpan,
        rowSpan,
      );
      placementRow = freeRow;
      placementColumn = freeColumn;
    }
    for (var r = placementRow; r < placementRow + rowSpan; r++) {
      for (var c = placementColumn; c < placementColumn + colSpan; c++) {
        occupied.add(r * columns + c);
      }
    }
    placements.add(
      _PlacedKey(
        key: key,
        row: placementRow,
        column: placementColumn,
        colSpan: colSpan,
        rowSpan: rowSpan,
      ),
    );
  }
  placements.sort((a, b) {
    final byRow = a.row.compareTo(b.row);
    return byRow != 0 ? byRow : a.column.compareTo(b.column);
  });
  return placements;
}

/// Grid-Delegate für das gespeicherte WYSIWYG-Raster: anders als das
/// Standard-Delegate kennt es freie Positionen und Spans je Taste.
class _WysiwygGridDelegate extends SliverGridDelegate {
  final List<_PlacedKey> placements;
  final int columns;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final double childAspectRatio;

  const _WysiwygGridDelegate({
    required this.placements,
    required this.columns,
    required this.mainAxisSpacing,
    required this.crossAxisSpacing,
    required this.childAspectRatio,
  });

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final usableCrossAxisExtent =
        constraints.crossAxisExtent - crossAxisSpacing * (columns - 1);
    final cellCrossAxisExtent = columns > 0 && usableCrossAxisExtent > 0
        ? usableCrossAxisExtent / columns
        : 0.0;
    final cellMainAxisExtent = childAspectRatio > 0
        ? cellCrossAxisExtent / childAspectRatio
        : 0.0;
    return _WysiwygGridLayout(
      placements: placements,
      cellMainAxisExtent: cellMainAxisExtent,
      cellCrossAxisExtent: cellCrossAxisExtent,
      mainAxisSpacing: mainAxisSpacing,
      crossAxisSpacing: crossAxisSpacing,
      crossAxisExtent: constraints.crossAxisExtent,
      reverseCrossAxis:
          constraints.crossAxisDirection == AxisDirection.left ||
          constraints.crossAxisDirection == AxisDirection.up,
    );
  }

  @override
  bool shouldRelayout(covariant _WysiwygGridDelegate oldDelegate) {
    if (oldDelegate.columns != columns ||
        oldDelegate.mainAxisSpacing != mainAxisSpacing ||
        oldDelegate.crossAxisSpacing != crossAxisSpacing ||
        oldDelegate.childAspectRatio != childAspectRatio ||
        oldDelegate.placements.length != placements.length) {
      return true;
    }
    for (var i = 0; i < placements.length; i++) {
      if (placements[i] != oldDelegate.placements[i]) return true;
    }
    return false;
  }
}

/// Layout: Geometrie je Kind aus der aufgelösten Position (Zeile, Spalte,
/// Spans). Die Platzierungen sind nach Zeile/Spalte sortiert und daher in
/// Scrollrichtung monoton, was das SliverGrid für seine Bereichssuche nutzt.
class _WysiwygGridLayout extends SliverGridLayout {
  final List<_PlacedKey> placements;
  final double cellMainAxisExtent;
  final double cellCrossAxisExtent;
  final double mainAxisSpacing;
  final double crossAxisSpacing;
  final double crossAxisExtent;
  final bool reverseCrossAxis;

  const _WysiwygGridLayout({
    required this.placements,
    required this.cellMainAxisExtent,
    required this.cellCrossAxisExtent,
    required this.mainAxisSpacing,
    required this.crossAxisSpacing,
    required this.crossAxisExtent,
    required this.reverseCrossAxis,
  });

  double get _mainAxisStride => cellMainAxisExtent + mainAxisSpacing;
  double get _crossAxisStride => cellCrossAxisExtent + crossAxisSpacing;

  double _mainExtentOf(_PlacedKey placement) =>
      placement.rowSpan * cellMainAxisExtent +
      (placement.rowSpan - 1) * mainAxisSpacing;

  double _crossExtentOf(_PlacedKey placement) =>
      placement.colSpan * cellCrossAxisExtent +
      (placement.colSpan - 1) * crossAxisSpacing;

  double _leadingOf(_PlacedKey placement) => placement.row * _mainAxisStride;

  double _trailingOf(_PlacedKey placement) =>
      _leadingOf(placement) + _mainExtentOf(placement);

  SliverGridGeometry _geometryOf(_PlacedKey placement) {
    final extent = _crossExtentOf(placement);
    final start = placement.column * _crossAxisStride;
    return SliverGridGeometry(
      scrollOffset: _leadingOf(placement),
      crossAxisOffset: reverseCrossAxis
          ? crossAxisExtent - start - extent
          : start,
      mainAxisExtent: _mainExtentOf(placement),
      crossAxisExtent: extent,
    );
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) {
    if (placements.isEmpty) return 0;
    // Erster Kindindex, dessen (ggf. mehrzeiliger) Bereich den Offset noch
    // schneidet – ein zeilenüberspannendes Kind kann weit vor seiner
    // Startzeile beginnen.
    for (var i = 0; i < placements.length; i++) {
      if (_trailingOf(placements[i]) > scrollOffset) return i;
    }
    return placements.length - 1;
  }

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) {
    if (placements.isEmpty) return 0;
    var result = 0;
    for (var i = 0; i < placements.length; i++) {
      if (_leadingOf(placements[i]) <= scrollOffset) {
        result = i;
      } else {
        break;
      }
    }
    return result;
  }

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    if (placements.isEmpty) {
      return const SliverGridGeometry(
        scrollOffset: 0,
        crossAxisOffset: 0,
        mainAxisExtent: 0,
        crossAxisExtent: 0,
      );
    }
    final clamped = index < 0
        ? 0
        : (index >= placements.length ? placements.length - 1 : index);
    return _geometryOf(placements[clamped]);
  }

  @override
  double computeMaxScrollOffset(int childCount) {
    if (placements.isEmpty || childCount <= 0) return 0;
    final count = childCount > placements.length
        ? placements.length
        : childCount;
    var maxExtent = 0.0;
    for (var i = 0; i < count; i++) {
      final trailing = _trailingOf(placements[i]);
      if (trailing > maxExtent) maxExtent = trailing;
    }
    return maxExtent;
  }
}
