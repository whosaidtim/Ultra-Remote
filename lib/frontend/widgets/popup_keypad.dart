import 'package:material_ui/material_ui.dart';

import '../../backend/models/popup_code.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'ir_button_tile.dart';

/// Öffnet das Popup-Raster einer Popup-Taste (wie der Ziffernblock
/// in AnyMote): ein zentrierter Dialog über abgedunkeltem Hintergrund
/// mit den [entries] als Tastenraster.
///
/// Tippen auf einen Eintrag mit Signal schließt das Popup und
/// liefert genau diesen Eintrag (dessen `code` sendet dann der
/// Aufrufer). Tippen auf den abgedunkelten Hintergrund oder ein
/// Zurück schließt ohne Ergebnis (`null`). Einträge ohne Signal
/// sind ausgegraut und nicht antippbar.
Future<PopupEntry?> showPopupKeypad(
  BuildContext context, {
  required List<PopupEntry> entries,
  String? title,
}) {
  return showDialog<PopupEntry>(
    context: context,
    builder: (context) => _PopupKeypad(entries: entries, title: title),
  );
}

/// Das Popup-Raster selbst (siehe [showPopupKeypad]).
///
/// Bewusst als `Wrap` fester Kachelgrößen (92 × 76 dp, Abstand
/// 10 dp) statt als Grid gebaut: Das bleibt bei jeder Eintragszahl
/// und Bildschirmbreite stabil (kein `shrinkWrap`-Scrollbereich in
/// einer Dialog-Spalte) und bricht auf schmalen Bildschirmen einfach
/// auf weniger Spalten um.
class _PopupKeypad extends StatelessWidget {
  final List<PopupEntry> entries;
  final String? title;

  const _PopupKeypad({required this.entries, this.title});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      // Die eigene Oberfläche zeichnet die abgerundete Fläche; der
      // Dialog selbst bleibt transparent, damit keine eckige
      // Hintergrundfläche hinter den Rundungen sichtbar wird.
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (title != null) ...<Widget>[
              Text(
                title!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
            ],
            if (entries.isEmpty)
              Text(
                'Keine Tasten vorhanden.',
                style: TextStyle(color: scheme.onSurfaceVariant),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final entry in entries) _PopupTile(entry: entry),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Eine Taste im Popup-Raster: Form und Eigenfarbe wie im
/// WYSIWYG-Raster der Fernbedienung, Inhalt je nach Symbol.
class _PopupTile extends StatelessWidget {
  final PopupEntry entry;

  const _PopupTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = entry.hasCode;
    // Eigene Farbe (ARGB) wie in `IrButtonTile`: ein Wert ohne
    // Alpha-Kanal wird als deckend behandelt.
    final Color? customColor = entry.colorValue == null
        ? null
        : Color(
            (entry.colorValue! >> 24) & 0xFF == 0
                ? 0xFF000000 | (entry.colorValue! & 0x00FFFFFF)
                : entry.colorValue!,
          );
    final background = customColor ?? scheme.surfaceContainerHigh;
    // Lesbare Vordergrundfarbe zur eigenen Farbe (wie `IrButtonTile`).
    final Color foreground = customColor == null
        ? scheme.onSurface
        : customColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;
    final iconColor = customColor != null ? foreground : scheme.primary;
    // Deaktivierte Einträge (ohne Signal) blasser zeichnen – Inhalt
    // und Fläche, wie bei ausgeblendeten Tasten im Raster.
    final contentColor = enabled
        ? foreground
        : foreground.withValues(alpha: 0.4);
    final resolvedIconColor = enabled
        ? iconColor
        : iconColor.withValues(alpha: 0.35);

    final shapeBorder = irButtonTileShapeBorder(
      entry.buttonShape,
      compact: false,
    );

    final label = entry.label.trim();
    final iconKey = entry.iconKey;
    // Nur ein bekanntes Symbol wird als Icon gezeichnet (wie in
    // `IrButtonTile`); ein unbekannter Schlüssel fällt auf die
    // große Bezeichnung zurück statt eine leere Icon-Fläche zu zeigen.
    final hasIcon =
        iconKey != null &&
        iconKey.isNotEmpty &&
        (IconCatalog.isCustomDrawnIcon(iconKey) ||
            IconCatalog.keyIcon(iconKey) != null);
    final effectiveIconKey = hasIcon ? iconKey : null;
    final Widget content;
    if (effectiveIconKey != null) {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconCatalog.iconWidget(
            effectiveIconKey,
            size: 30,
            color: resolvedIconColor,
          ),
          if (label.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                entry.label,
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.15,
                  color: contentColor,
                ),
              ),
            ),
          ],
        ],
      );
    } else if (label.isNotEmpty) {
      // Ohne Symbol trägt die (in der Regel kurze) Bezeichnung die
      // Taste, z. B. eine große Ziffer – ein Untertext existiert
      // bei Popup-Einträgen nicht. Die FittedBox lässt längere
      // Bezeichnungen schrumpfen statt überlaufen.
      content = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          entry.label,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: contentColor,
          ),
        ),
      );
    } else {
      content = const SizedBox.shrink();
    }

    final tile = Semantics(
      button: true,
      enabled: enabled,
      label: label.isEmpty ? 'Taste' : 'Taste $label',
      child: Material(
        color: enabled ? background : background.withValues(alpha: 0.5),
        shape: shapeBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shapeBorder,
          onTap: enabled
              ? () {
                  Haptics.tap();
                  Navigator.of(context).pop(entry);
                }
              : null,
          splashColor: foreground.withValues(alpha: 0.12),
          highlightColor: Colors.transparent,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Center(child: content),
          ),
        ),
      ),
    );

    final sized = SizedBox(width: 92, height: 76, child: tile);
    // Ohne Signal erklärt der Tooltip, warum die Taste nicht
    // antippbar ist; mit Signal braucht es keinen zusätzlichen Text.
    return enabled
        ? sized
        : Tooltip(message: 'Kein Signal zugewiesen', child: sized);
  }
}
