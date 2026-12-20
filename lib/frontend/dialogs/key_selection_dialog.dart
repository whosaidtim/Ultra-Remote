import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/ir/ir_code_describer.dart';
import '../../backend/models/ir_code.dart';
import '../../backend/models/ir_key.dart';
import '../providers/app_providers.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Eine Taste zur Auswahl im Tasten-Auswahl-Dialog
/// ([showKeySelectionDialog]).
///
/// [sourceKey] ist nur bei der Übernahme aus einer eigenen Fernbedienung
/// gesetzt und dient dort der Layout-Übernahme (Rasterposition, Spannen,
/// Farbe, Form, Freiform-Layout); bei Tasten aus der Gerätedatenbank
/// bleibt er `null`.
class SelectableKeySource {
  final String label;
  final String? iconKey;
  final IrCode code;

  /// Die ursprüngliche Taste bei der Eigenkopie, sonst `null`.
  final IrKey? sourceKey;

  const SelectableKeySource({
    required this.label,
    this.iconKey,
    required this.code,
    this.sourceKey,
  });
}

/// Zeigt eine auswählbare Liste von Tasten mit Test-Senden je Taste.
///
/// Zu Beginn sind alle Einträge ausgewählt. Über die Kopfzeile lässt sich
/// die Auswahl mit „Alle auswählen“ / „Alle abwählen“ komplett setzen oder
/// leeren; der Test-Button je Zeile sendet das Signal, ohne die Auswahl zu
/// verändern. Liefert die gewählten Einträge in der ursprünglichen
/// Reihenfolge oder `null` bei Abbruch.
Future<List<SelectableKeySource>?> showKeySelectionDialog(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required List<SelectableKeySource> keys,
  String confirmLabel = 'Übernehmen',
}) {
  return showDialog<List<SelectableKeySource>>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _KeySelectionDialog(
      title: title,
      keys: keys,
      confirmLabel: confirmLabel,
    ),
  );
}

/// Auswahl-Dialog für Tasten (Muster des Geräte-Auswahl-Dialogs im
/// Import-Dialog: feste Breite, feste Listenhöhe, `scrollable: true` als
/// Sicherheitsnetz – KEINE shrinkWrap-Liste in einer Flexible-Column im
/// AlertDialog, weil der Dialog intrinsische Maße abfragt und ein
/// shrinkWrap-Viewport keine liefern kann; der Dialog würde nie
/// erscheinen).
class _KeySelectionDialog extends ConsumerStatefulWidget {
  final String title;
  final List<SelectableKeySource> keys;
  final String confirmLabel;

  const _KeySelectionDialog({
    required this.title,
    required this.keys,
    required this.confirmLabel,
  });

  @override
  ConsumerState<_KeySelectionDialog> createState() =>
      _KeySelectionDialogState();
}

class _KeySelectionDialogState extends ConsumerState<_KeySelectionDialog> {
  late final Set<int> _selected;

  @override
  void initState() {
    super.initState();
    _selected = <int>{for (var i = 0; i < widget.keys.length; i++) i};
  }

  bool get _allSelected =>
      widget.keys.isNotEmpty && _selected.length == widget.keys.length;

  /// Gewählte Einträge in der ursprünglichen Reihenfolge.
  List<SelectableKeySource> get _chosen => <SelectableKeySource>[
    for (var i = 0; i < widget.keys.length; i++)
      if (_selected.contains(i)) widget.keys[i],
  ];

  void _selectAll() {
    Haptics.tap();
    setState(() {
      _selected
        ..clear()
        ..addAll(<int>[for (var i = 0; i < widget.keys.length; i++) i]);
    });
  }

  void _selectNone() {
    Haptics.tap();
    setState(() => _selected.clear());
  }

  /// Sendet die Taste zum Testen, ohne die Auswahl zu verändern.
  Future<void> _testKey(SelectableKeySource source) async {
    Haptics.tap();
    final outcome = await ref.read(irSendServiceProvider).sendCode(source.code);
    if (!mounted) return;
    showSendOutcome(context, outcome);
  }

  /// Kleine Icon-Vorschau in einer 36-dp-Box (Fallback: Tastensymbol).
  Widget _buildIconPreview(ColorScheme scheme, String? iconKey) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      // Über den Widget-Helfer zeichnen, damit eigene Glyphen
      // (Sonne +/−, K+/K−) statt ihrer Platzhalter erscheinen.
      child: iconKey == null
          ? Icon(
              Icons.touch_app,
              size: 18,
              color: scheme.onSecondaryContainer,
            )
          : IconCatalog.iconWidget(
              iconKey,
              size: 18,
              color: scheme.onSecondaryContainer,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Feste, von der Bildschirmhöhe abgeleitete Listenhöhe (Muster aus
    // dem Import-Auswahldialog): Die feste Breite (SizedBox unten) stoppt
    // die intrinsische Abfrage des AlertDialogs an der SizedBox, die
    // Höhenkappe hält die Liste kompakt; `scrollable: true` fängt Reste
    // (Querformat, große Schrift) als Scrollen statt als Überlauf ab.
    final listMaxHeight = (MediaQuery.sizeOf(context).height - 420)
        .clamp(96.0, 360.0)
        .toDouble();
    final listHeight = widget.keys.isEmpty
        ? 56.0
        : (widget.keys.length * 72.0).clamp(56.0, listMaxHeight).toDouble();

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.touch_app),
      title: Text(widget.title),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Kopfzeile: Auswahl komplett setzen oder leeren.
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                TextButton(
                  onPressed: _allSelected ? null : _selectAll,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Alle auswählen'),
                ),
                TextButton(
                  onPressed: _selected.isEmpty ? null : _selectNone,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Alle abwählen'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: listHeight,
              child: widget.keys.isEmpty
                  ? Center(
                      child: Text(
                        'Keine Tasten vorhanden.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.builder(
                      itemCount: widget.keys.length,
                      itemBuilder: (context, index) {
                        final source = widget.keys[index];
                        final checked = _selected.contains(index);
                        return CheckboxListTile(
                          key: ValueKey<int>(index),
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: checked,
                          onChanged: (value) {
                            Haptics.tap();
                            setState(() {
                              if (value == true) {
                                _selected.add(index);
                              } else {
                                _selected.remove(index);
                              }
                            });
                          },
                          // Bei führender Checkbox (controlAffinity:
                          // leading) landet `secondary` auf der
                          // gegenüberliegenden Seite – dort sitzt der
                          // Test-Button, ohne die Checkbox zu verdrängen.
                          secondary: IconButton(
                            tooltip: 'Signal testen',
                            icon: const Icon(Icons.send_outlined),
                            onPressed: () => unawaited(_testKey(source)),
                          ),
                          title: Row(
                            children: <Widget>[
                              _buildIconPreview(scheme, source.iconKey),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  source.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            IrCodeDescriber.describe(source.code),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_selected.length} von ${widget.keys.length} ausgewählt',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _selected.isEmpty
              ? null
              : () {
                  Haptics.press();
                  Navigator.of(context).pop(_chosen);
                },
          child: Text('${widget.confirmLabel} (${_selected.length})'),
        ),
      ],
    );
  }
}
