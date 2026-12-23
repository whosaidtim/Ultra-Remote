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
import '../../../backend/models/gradient_spec.dart';
import '../../../backend/models/ir_key.dart';
import '../../../backend/models/popup_code.dart';
import '../../../backend/models/remote_device.dart';
import '../../dialogs/add_key_source.dart';
import '../../dialogs/remote_actions.dart';
import '../../dialogs/signal_editor_dialog.dart';
import '../../providers/app_providers.dart';
import '../../providers/remote_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ir_button_tile.dart';
import '../../widgets/popup_keypad.dart';

/// Ansicht einer Fernbedienung: Tastenraster mit haptischem Feedback,
/// Senden per Fingertipp und Bearbeiten per Langdruck.
class RemoteScreen extends ConsumerWidget {
  /// Bottom-Sheet zur Export-Formatwahl (nur Inhaltshöhe): großer
  /// Titel „Exportieren“, Untertitel „Wähle ein Format aus“ und
  /// zwei Format-Kacheln – Ultra Remote (App-Icon ohne
  /// Hintergrund) für `.ultraremote`, Flipper Zero (Delfin-Logo)
  /// für `.ir`. Die Auswahl schließt das Sheet und startet den
  /// jeweiligen Flow (Teilen/Export bzw. Flipper-Speichern).
  Future<void> _showExportSheet(
    BuildContext context,
    WidgetRef ref,
    RemoteDevice device,
    RemoteWithKeys data,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;

        Widget optionTile({
          required Widget icon,
          required String title,
          required String subtitle,
          required VoidCallback onTap,
        }) {
          return InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: icon,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          );
        }

        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Exportieren',
                  style: Theme.of(sheetContext).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  'Wähle ein Format aus',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 18),
                optionTile(
                  icon: Image.asset(
                    'assets/app_icon_foreground.png',
                    width: 38,
                    height: 38,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Icon(
                      Icons.settings_remote,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                  title: 'Ultra Remote',
                  subtitle: '.ultraremote · Teilen und Speichern',
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await shareRemoteFlow(context, ref, device);
                  },
                ),
                const SizedBox(height: 10),
                optionTile(
                  icon: Image.asset(
                    'assets/flipper_icon.png',
                    width: 36,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        Icon(Icons.memory, color: scheme.onSecondaryContainer),
                  ),
                  title: 'Flipper Zero',
                  subtitle: '.ir · Für Flipper Zero exportieren',
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _exportFlipper(context, data);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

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

  /// Öffnet das Popup-Raster (Ziffernblock/freie Belegung) und
  /// sendet den gewählten Eintrag.
  Future<void> _openPopup(
    BuildContext context,
    WidgetRef ref,
    List<PopupEntry> entries, {
    String? title,
  }) async {
    final entry = await showPopupKeypad(
      context,
      entries: entries,
      title: title,
    );
    final code = entry?.code;
    if (code == null || !context.mounted) return;
    final outcome = await ref.read(irSendServiceProvider).sendCode(code);
    if (!context.mounted) return;
    showSendOutcome(context, outcome);
  }

  Future<void> _pressKey(BuildContext context, WidgetRef ref, IrKey key) async {
    Haptics.tap();
    // Popup-Taste (Altbestand): Raster mit den Einträgen öffnen,
    // der gewählte Eintrag wird gesendet.
    if (isPopupCode(key.code)) {
      await _openPopup(
        context,
        ref,
        popupEntriesOf(key.code),
        title: key.label,
      );
      return;
    }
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
    // überlappende/unvollständige Raster-Layouts werden defensiv aufgelöst,
    // Freiform-Tasten behalten ihre exakten effektiven Werte.
    final columns = _effectiveGridColumns(device.gridColumns);
    final placements = _resolveKeyPlacements(keys, columns);
    // Kachel-Abstand aus dem Modell (0–24 dp, Standard 10): gilt in
    // beiden Achsen gleichermaßen als Zwischenraum und (im Delegate)
    // als Außenrand.
    final keySpacing = device.keySpacing.clamp(0.0, 24.0).toDouble();
    // Gemeinsame Außen-Silhouette aller Tasten als Schatten-Maske
    // (nur Hellmodus): Jede Taste begrenzt ihren Schatten damit auf
    // den Außenbereich der Anordnung – Schatten liegen nie auf
    // Tasten (Nachbarn, Nähte, Mittelloch), sondern nur auf dem
    // Hintergrund nach außen. Die Kachelrechtecke spiegeln exakt
    // die Geometrie von `_WysiwygGridLayout` (inkl. Sektor-
    // Ausblutung); die Quer-Ausdehnung des SliverGrids ist die
    // volle Bildschirmbreite (kein seitliches Padding).
    final tileRects = <Rect>[];
    Path? shadowMaskPath;
    Path? shadowMaskHolesPath;
    if (scheme.brightness == Brightness.light && placements.isNotEmpty) {
      final cellExtent =
          (MediaQuery.sizeOf(context).width - keySpacing * (columns + 1)) /
          columns;
      if (cellExtent > 0) {
        final shapes = <({Rect rect, ShapeBorder border})>[];
        for (final placement in placements) {
          final wedge = placement.key.buttonShape.startsWith('wedge');
          final bleed = wedge ? keySpacing / 2 : 0.0;
          final extra = wedge ? keySpacing : 0.0;
          final rect = Rect.fromLTWH(
            keySpacing + placement.x * (cellExtent + keySpacing) - bleed,
            keySpacing + placement.y * (cellExtent + keySpacing) - bleed,
            placement.width * cellExtent +
                (placement.width - 1) * keySpacing +
                extra,
            placement.height * cellExtent +
                (placement.height - 1) * keySpacing +
                extra,
          );
          tileRects.add(rect);
          shapes.add((
            rect: rect,
            border: irButtonTileShapeBorder(
              placement.key.buttonShape,
              compact: false,
            ),
          ));
        }
        final mask = irButtonArrangementSilhouette(shapes);
        shadowMaskPath = mask.silhouette;
        shadowMaskHolesPath = mask.holes;
      }
    }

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
          // Stift-Button: Popup zur Auswahl, ob die Details der
          // Fernbedienung oder ihre Tasten bearbeitet werden.
          MenuAnchor(
            style: const MenuStyle(alignment: AlignmentDirectional.bottomEnd),
            builder: (context, controller, child) {
              return IconButton(
                tooltip: 'Bearbeiten',
                icon: const Icon(Icons.edit_outlined),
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
                leadingIcon: const Icon(Icons.info_outline),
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
                child: const Text('Tasten bearbeiten'),
              ),
            ],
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
                leadingIcon: Icon(
                  device.isFavorite ? Icons.push_pin : Icons.push_pin_outlined,
                  color: device.isFavorite ? scheme.primary : null,
                ),
                onPressed: () {
                  Haptics.tap();
                  ref
                      .read(remoteRepositoryProvider)
                      .setFavorite(device.id, !device.isFavorite);
                },
                child: Text(
                  device.isFavorite ? 'Anheftung lösen' : 'Oben anheften',
                ),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.drive_file_move_outlined),
                onPressed: () async {
                  Haptics.tap();
                  await moveRemoteToRoomFlow(context, ref, device);
                },
                child: const Text('In Raum verschieben'),
              ),
              // Exportieren: ein normaler Button – schließt das
              // Menü und öffnet ein Bottom-Sheet zur Formatwahl
              // (.ultraremote der App oder .ir des Flipper Zero).
              MenuItemButton(
                leadingIcon: const Icon(Icons.upload_outlined),
                onPressed: () {
                  Haptics.tap();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) {
                      _showExportSheet(context, ref, device, data);
                    }
                  });
                },
                child: const Text('Exportieren'),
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
      // Schwebender Popup-Button (nur wenn diese Fernbedienung
      // Popup-Tasten hat): öffnet das Ziffernblock-/Popup-Raster.
      floatingActionButton: device.popupEntries.isEmpty
          ? null
          : FloatingActionButton(
              heroTag: 'popup_keys',
              tooltip: 'Popup-Tasten',
              onPressed: () => _openPopup(context, ref, device.popupEntries),
              child: const Icon(Icons.dialpad_outlined),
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
                  // Erste Taste über den geteilten Flow anlegen.
                  onPressed: () {
                    showAddKeySourceFlow(
                      context,
                      ref,
                      remoteId: remoteId,
                      openManual: () => _openSignalEditor(context, ref),
                    );
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Erste Taste anlegen'),
                ),
              ),
            )
          else
            Expanded(
              // Lazy SliverGrid mit eigenem Delegate: Raster-Tasten sitzen
              // an ihrer gespeicherten Zelle (ggf. mehrere Zeilen/Spalten
              // überspannend, leere Zellen bleiben leer); Freiform-Tasten
              // sitzen an ihrer exakten Position und dürfen überlappen.
              child: CustomScrollView(
                slivers: <Widget>[
                  // Padding-Entscheidung: Links/rechts/oben liefert das
                  // _WysiwygGridDelegate selbst den Außenrand (= Abstand
                  // aus dem Modell) – ein zusätzliches SliverPadding
                  // würde den Rand verdoppeln. Unten bleibt nur der
                  // Abstand als Abschluss (kein schwebender Button
                  // mehr, der Platz bräuchte).
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(0, 0, 0, keySpacing),
                    sliver: SliverGrid.builder(
                      gridDelegate: _WysiwygGridDelegate(
                        placements: placements,
                        columns: columns,
                        mainAxisSpacing: keySpacing,
                        crossAxisSpacing: keySpacing,
                        // Quadratische Zellen wie im Editor
                        // (childAspectRatio 1,0): Sektor-Scheiben
                        // skalieren über die kürzere Seite und
                        // würden bei gestauchten Zellen (1,02)
                        // an den Diagonalen um ~2 % versetzt
                        // brechen (sichtbare Kanten im Kreis).
                        childAspectRatio: 1.0,
                      ),
                      itemCount: placements.length,
                      itemBuilder: (context, index) {
                        final key = placements[index].key;
                        final gradient = gradientSpecOf(key.code);
                        return IrButtonTile(
                          key: ValueKey<String>('ir-key-${key.id}'),
                          label: key.label,
                          iconKey: key.iconKey,
                          accent: key.iconKey == 'power',
                          colorValue: key.colorValue,
                          gradientColors: gradient?.colors
                              .map((value) => Color(value))
                              .toList(),
                          gradientRing: gradient?.style == GradientStyle.ring,
                          buttonShape: key.buttonShape,
                          showLabel: key.showLabel,
                          shadowMaskPath: shadowMaskPath,
                          shadowMaskHolesPath: shadowMaskHolesPath,
                          shadowMaskOrigin: index < tileRects.length
                              ? tileRects[index].topLeft
                              : null,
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

/// Effektive Spaltenzahl des Rasters (`RemoteDevice.gridColumns`, 2–12):
/// ungültige Werte (≤ 0) fallen auf den Standard 4 zurück, zu kleine Werte
/// werden auf 2 angehoben und übermäßige Werte auf 12 gedeckelt.
int _effectiveGridColumns(int raw) {
  if (raw <= 0) return 4;
  if (raw < 2) return 2;
  return raw > 12 ? 12 : raw;
}

/// Eine Taste mit aufgelöster Position in Raster-Einheiten (als `double`).
///
/// Raster-Tasten tragen ihre ganzzahlige Zelle aus der Fallback-Auflösung
/// (siehe [_resolveKeyPlacements]) als double; Freiform-Tasten tragen ihre
/// exakten effektiven Werte (`effectiveX/Y/W/H` aus dem Backend), ohne
/// Einrasten auf ganze Zellen.
class _PlacedKey {
  final IrKey key;

  /// Linke Kante in Raster-Einheiten (Spalten) bzw. Raster-Zelle.
  final double x;

  /// Obere Kante in Raster-Einheiten (Zeilen) bzw. Raster-Zelle.
  final double y;

  /// Breite in Raster-Einheiten bzw. Spalten-Spanne.
  final double width;

  /// Höhe in Raster-Einheiten bzw. Zeilen-Spanne.
  final double height;

  /// `true`, wenn die Taste ein Freiform-Layout (`hasFreeformLayout`) hat
  /// und ihre Werte unverändert aus `effectiveX/Y/W/H` stammen.
  final bool isFreeform;

  const _PlacedKey({
    required this.key,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.isFreeform,
  });

  @override
  bool operator ==(Object other) =>
      other is _PlacedKey &&
      other.key.id == key.id &&
      other.x == x &&
      other.y == y &&
      other.width == width &&
      other.height == height &&
      other.isFreeform == isFreeform;

  @override
  int get hashCode => Object.hash(key.id, x, y, width, height, isFreeform);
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

/// Defensive Bereinigung einer Freiform-Koordinate: nur endliche,
/// nicht-negative Werte sind brauchbar (die Backend-Getter liefern bereits
/// bereinigte Werte; dies schützt zusätzlich vor defekten Alt-Daten).
double _sanitizedCoordinate(double value) =>
    value.isFinite && value > 0 ? value : 0.0;

/// Defensive Bereinigung einer Freiform-Ausdehnung: nur endliche, positive
/// Werte sind brauchbar, sonst eine Rasterzelle als Ausdehnung.
double _sanitizedExtent(double value) =>
    value.isFinite && value > 0 ? value : 1.0;

/// Löst die gespeicherten Positionen aller Tasten auf (für das SliverGrid).
///
/// Raster-Tasten (ohne Freiform-Layout) behalten die bisherige Logik: Die
/// gespeicherte Zelle wird übernommen, wenn sie im Raster liegt und kein
/// bereits belegtes Feld schneidet. Sonst (Alt-Daten mit Standardwerten wie
/// Zeile/Spalte 0/0 bei mehreren Tasten, ungültige Koordinaten oder
/// Überlappungen) folgt die Taste sequenziell der ersten freien Zelle – so
/// stapeln sich Raster-Tasten nie und keine Taste geht verloren.
///
/// Freiform-Tasten (`hasFreeformLayout`) behalten dagegen ihre exakte
/// effektive Position/Größe (`effectiveX/Y/W/H` in Raster-Einheiten): kein
/// Einrasten, keine Fallback-Umsiedlung und keine Belegungsprüfung – sie
/// dürfen sich auch überlappen. Lediglich defensiv wird die Breite auf das
/// Raster begrenzt, damit keine Taste breiter als die Sliver-Breite wird.
///
/// Die Reihenfolge der übergebenen Liste wird bewusst beibehalten (keine
/// Sortierung nach Position): Überlappende Freiform-Tasten werden so in
/// Listenreihenfolge gezeichnet, spätere Tasten liegen oben.
List<_PlacedKey> _resolveKeyPlacements(List<IrKey> keys, int columns) {
  final occupied = <int>{};
  final placements = <_PlacedKey>[];
  for (final key in keys) {
    if (key.hasFreeformLayout) {
      var x = _sanitizedCoordinate(key.effectiveX);
      var width = _sanitizedExtent(key.effectiveW);
      // Nur bei defekten Daten greifen: Taste muss innerhalb der
      // Spaltenzahl bleiben (gültige Editor-Daten erfüllen das bereits).
      if (x >= columns) x = columns - 1.0;
      if (x + width > columns) width = columns - x;
      placements.add(
        _PlacedKey(
          key: key,
          x: x,
          y: _sanitizedCoordinate(key.effectiveY),
          width: width,
          height: _sanitizedExtent(key.effectiveH),
          isFreeform: true,
        ),
      );
      continue;
    }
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
        x: placementColumn.toDouble(),
        y: placementRow.toDouble(),
        width: colSpan.toDouble(),
        height: rowSpan.toDouble(),
        isFreeform: false,
      ),
    );
  }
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
    // Zellmaß: Außenrand links+rechts (2 × Abstand) plus die
    // Zwischenräume (columns − 1) × Abstand von der Querausdehnung
    // abziehen, Rest durch die Spaltenzahl teilen. Der Außenrand ist
    // in diesem Delegate der einzige Rand (das umgebende SliverPadding
    // trägt links/rechts/oben 0 – keine Doppelzählung).
    final usableCrossAxisExtent =
        constraints.crossAxisExtent - crossAxisSpacing * (columns + 1);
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
      mainAxisMargin: mainAxisSpacing,
      crossAxisMargin: crossAxisSpacing,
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

/// Layout: Geometrie je Kind aus der aufgelösten Position in
/// Raster-Einheiten (double). Pixelgenau abgeleitet aus den Zellmaßen:
/// führende Kante = Außenrand + Koordinate × (Zellmaß + Spacing),
/// Ausdehnung = Spanne × Zellmaß + (Spanne − 1) × Spacing. Der
/// Außenrand ist auf allen Seiten derselbe Abstand wie der
/// Zwischenraum (Hauptachse: oberer/unterer Rand, Querachse:
/// linker/rechter Rand) und wird hier einmalig eingerechnet – das
/// umgebende `SliverPadding` trägt dafür 0 (siehe Übergabestelle im
/// Screen). Für ganzzahlige Rasterwerte ist das exakt die bisherige
/// Rechnung plus Rand; Freiform-Werte werden anteilig (nicht auf
/// ganze Zellen eingerastet) umgesetzt, nur um den Rand verschoben.
/// Sektor-Tasten (`wedge*`, Form über `_PlacedKey.key.buttonShape`
/// verfügbar) bluten je um den halben Abstand nach außen aus
/// (Leading − Abstand/2, Ausdehnung + Abstand), damit Nachbar-Segmente
/// lückenlos aneinanderstoßen; der Außenrand (= Abstand) deckt diese
/// Ausdehnung an allen Seiten ab. Die Kindreihenfolge ist die
/// Listenreihenfolge der Platzierungen (Stapelreihenfolge bei
/// Überlappungen) – `SliverGridLayout` erlaubt
/// beliebige Platzierung, daher suchen `getMin…`/`getMax…` ohne
/// Monotonie-Annahme in einem Vollscan.
class _WysiwygGridLayout extends SliverGridLayout {
  final List<_PlacedKey> placements;
  final double cellMainAxisExtent;
  final double cellCrossAxisExtent;
  final double mainAxisSpacing;
  final double crossAxisSpacing;

  /// Außenrand in der Hauptachse (oben und unten, = [mainAxisSpacing]).
  final double mainAxisMargin;

  /// Außenrand in der Querachse (links und rechts,
  /// = [crossAxisSpacing]).
  final double crossAxisMargin;
  final double crossAxisExtent;
  final bool reverseCrossAxis;

  const _WysiwygGridLayout({
    required this.placements,
    required this.cellMainAxisExtent,
    required this.cellCrossAxisExtent,
    required this.mainAxisSpacing,
    required this.crossAxisSpacing,
    required this.mainAxisMargin,
    required this.crossAxisMargin,
    required this.crossAxisExtent,
    required this.reverseCrossAxis,
  });

  double get _mainAxisStride => cellMainAxisExtent + mainAxisSpacing;
  double get _crossAxisStride => cellCrossAxisExtent + crossAxisSpacing;

  /// Ob die Taste ein Sektor-Segment (`wedge*`) ist (Form direkt an
  /// der platzierten Taste verfügbar, kein Durchreichen nötig).
  /// Solche Rechtecke bluten je um den halben Abstand aus, damit
  /// benachbarte Segmente lückenlos aneinanderstoßen (Donut); alle
  /// übrigen Formen behalten den Abstand unverändert.
  bool _isWedge(_PlacedKey placement) =>
      placement.key.buttonShape.startsWith('wedge');

  // Ausdehnung einer Spanne (ganzzahlig oder frei) in Pixeln; bei sehr
  // kleinen freien Spannen kann die Formel negativ werden (Spacing überwiegt)
  // – dann auf 0 begrenzen, damit nie negative Extents entstehen.
  // Sektor-Segmente erhalten zusätzlich den vollen Abstand (je halb
  // nach innen/außen über Leading und Trailing verteilt).
  double _mainExtentOf(_PlacedKey placement) {
    final extent =
        placement.height * cellMainAxisExtent +
        (placement.height - 1) * mainAxisSpacing +
        (_isWedge(placement) ? mainAxisSpacing : 0.0);
    return extent > 0 ? extent : 0.0;
  }

  double _crossExtentOf(_PlacedKey placement) {
    final extent =
        placement.width * cellCrossAxisExtent +
        (placement.width - 1) * crossAxisSpacing +
        (_isWedge(placement) ? crossAxisSpacing : 0.0);
    return extent > 0 ? extent : 0.0;
  }

  double _leadingOf(_PlacedKey placement) =>
      mainAxisMargin +
      placement.y * _mainAxisStride -
      (_isWedge(placement) ? mainAxisSpacing / 2 : 0.0);

  double _trailingOf(_PlacedKey placement) =>
      _leadingOf(placement) + _mainExtentOf(placement);

  SliverGridGeometry _geometryOf(_PlacedKey placement) {
    final extent = _crossExtentOf(placement);
    // Sektor-Segmente wie in der Hauptachse um den halben Abstand
    // Richtung Anfang ausbluten lassen (Ausdehnung oben bereits
    // um den vollen Abstand vergrößert); der Außenrand deckt das ab.
    final start =
        crossAxisMargin +
        placement.x * _crossAxisStride -
        (_isWedge(placement) ? crossAxisSpacing / 2 : 0.0);
    final crossOffset = reverseCrossAxis
        ? crossAxisExtent - start - extent
        : start;
    return SliverGridGeometry(
      scrollOffset: _leadingOf(placement),
      // Gegen Rundungsfehler bei der Umkehrung der Querrichtung absichern:
      // der Offset darf nie negativ werden.
      crossAxisOffset: crossOffset > 0 ? crossOffset : 0.0,
      mainAxisExtent: _mainExtentOf(placement),
      crossAxisExtent: extent,
    );
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) {
    if (placements.isEmpty) return 0;
    // Kleinster Kindindex, dessen (ggf. mehrzeiliger/freier) Bereich den
    // Offset noch schneidet oder dahinter liegt: Ein zeilenüberspannendes
    // Kind kann seinen Bereich weit vor seiner Startzeile beginnen lassen,
    // und die Kindreihenfolge ist nicht nach Position sortiert (siehe oben)
    // – daher Vollscan statt Abbruch bei der ersten „zu späten“ Taste.
    for (var i = 0; i < placements.length; i++) {
      if (_trailingOf(placements[i]) > scrollOffset) return i;
    }
    return placements.length - 1;
  }

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) {
    if (placements.isEmpty) return 0;
    // Größter Kindindex, der bei diesem Offset beginnt oder davor liegt.
    // Ohne Sortierung kein Abbruch an der ersten späteren Taste: Eine
    // weiter hinten gelistete Taste kann oben liegen (und umgekehrt).
    var result = 0;
    for (var i = 0; i < placements.length; i++) {
      if (_leadingOf(placements[i]) <= scrollOffset) {
        result = i;
      }
    }
    // Sicherstellen, dass der Zielbereich den ersten noch sichtbaren Index
    // (kleinster Index mit trailing > Offset, s. getMinChildIndex… für
    // kleinere Offsets) nicht ausschließt: Enden alle früheren Tasten
    // schon oberhalb und diese Taste beginnt erst hinter dem Cache-Ende
    // (Lücke), würde RenderSliverGrid sonst einen leeren Bereich vorfinden.
    for (var i = 0; i < placements.length; i++) {
      if (_trailingOf(placements[i]) > scrollOffset) {
        if (i > result) result = i;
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
    // Gesamthöhe = größtes trailing über alle Tasten plus der untere
    // Außenrand – damit sind auch Freiform-Tasten am unteren Rand
    // (effectiveY + effectiveH) und zeilenüberspannende Raster-Tasten
    // vollständig eingeschlossen, unabhängig von ihrer Listenposition.
    if (placements.isEmpty || childCount <= 0) return 0;
    final count = childCount > placements.length
        ? placements.length
        : childCount;
    var maxExtent = 0.0;
    for (var i = 0; i < count; i++) {
      // Sektor-Ausdehnung (halber Abstand am Trailing) wird vom
      // bereits vorhandenen unteren Außenrand aufgefangen: Für den
      // Content zählt das unexpandierte Trailing, sodass die
      // Ausdehnung nicht über den bisherigen Content hinausschießt
      // (am oberen Rand deckt der Außenrand die Ausdehnung ebenso ab).
      // `getMin…/getMax…` arbeiten dagegen weiter auf den finalen
      // (expandierten) Offsets aus `_leadingOf`/`_trailingOf`.
      final trailing =
          _trailingOf(placements[i]) -
          (_isWedge(placements[i]) ? mainAxisSpacing / 2 : 0.0);
      if (trailing > maxExtent) maxExtent = trailing;
    }
    return maxExtent + mainAxisMargin;
  }
}
