import 'package:material_ui/material_ui.dart';

import '../utils/icon_catalog.dart';

/// Animierte IR-Taste für das Tastenraster einer Fernbedienung.
///
/// Reagiert auf Berührung mit einer kurzen Skalierung und zeigt entweder
/// Symbol + Bezeichnung oder eine große Bezeichnung (z. B. Ziffern).
class IrButtonTile extends StatefulWidget {
  final String label;
  final String? iconKey;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Hervorgehobene Darstellung (z. B. für die Ein/Aus-Taste).
  final bool accent;

  /// Kompakte Darstellung: nur Symbol mit Tooltip (z. B. für das Fadenkreuz
  /// des Signal-Finders).
  final bool compact;

  /// `false` blendet die Taste aus (deaktiviert, z. B. wenn das Signal fehlt).
  final bool enabled;

  /// Eigene Hintergrundfarbe als ARGB-Wert (z. B. aus dem WYSIWYG-Editor);
  /// `null` = Standardfarbe (bzw. Akzentfarbe für die Power-Taste). Eine
  /// gesetzte Farbe schlägt die Akzentdarstellung.
  final int? colorValue;

  const IrButtonTile({
    super.key,
    required this.label,
    required this.iconKey,
    required this.onTap,
    this.onLongPress,
    this.accent = false,
    this.compact = false,
    this.enabled = true,
    this.colorValue,
  });

  @override
  State<IrButtonTile> createState() => _IrButtonTileState();
}

class _IrButtonTileState extends State<IrButtonTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = IconCatalog.keyIcon(widget.iconKey);
    // Eigene Farbe (ARGB) hat Vorrang vor der Akzentdarstellung. Ein Wert
    // ohne Alpha-Kanal (z. B. reines RGB) wird als deckend behandelt.
    final Color? customColor = widget.colorValue == null
        ? null
        : Color(
            (widget.colorValue! >> 24) & 0xFF == 0
                ? 0xFF000000 | (widget.colorValue! & 0x00FFFFFF)
                : widget.colorValue!,
          );
    final background =
        customColor ??
        (widget.accent ? scheme.errorContainer : scheme.surfaceContainerHigh);
    // Lesbare Vordergrundfarbe zur eigenen Farbe: helle Farbe (Luminanz über
    // der Schwelle) bekommt dunklen Text, dunkle Farbe hellen Text.
    final foreground = customColor == null
        ? (widget.accent ? scheme.onErrorContainer : scheme.onSurface)
        : customColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;
    final iconColor = customColor != null
        ? foreground
        : (widget.accent ? scheme.onErrorContainer : scheme.primary);
    final isShortLabel = widget.label.trim().length <= 2;

    final tile = Semantics(
      button: true,
      enabled: widget.enabled,
      label: 'Taste ${widget.label}',
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: Material(
          color: widget.enabled
              ? background
              : customColor != null
              ? customColor.withValues(alpha: 0.45)
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(widget.compact ? 18 : 22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTapDown: widget.enabled ? (_) => _setPressed(true) : null,
            onTapUp: widget.enabled ? (_) => _setPressed(false) : null,
            onTapCancel: widget.enabled ? () => _setPressed(false) : null,
            onTap: widget.enabled ? widget.onTap : null,
            onLongPress: widget.enabled ? widget.onLongPress : null,
            splashColor: customColor != null
                ? foreground.withValues(alpha: 0.15)
                : widget.accent
                ? scheme.onErrorContainer.withValues(alpha: 0.12)
                : scheme.primary.withValues(alpha: 0.12),
            highlightColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Center(
                child: widget.compact && icon != null
                    ? Icon(
                        icon,
                        size: 26,
                        color: widget.enabled
                            ? iconColor
                            : foreground.withValues(alpha: 0.35),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          // Kleine Zellen (z. B. viele Spalten im Raster):
                          // Symbol kleiner und nur Symbol statt Symbol +
                          // Bezeichnung, damit nichts überläuft.
                          final onlyIcon =
                              icon != null &&
                              widget.label.trim().isNotEmpty &&
                              (constraints.maxHeight < 42 ||
                                  constraints.maxWidth < 44);
                          final double iconSize =
                              constraints.maxHeight < 36 ||
                                  constraints.maxWidth < 36
                              ? 18
                              : constraints.maxHeight < 48 ||
                                    constraints.maxWidth < 48
                              ? 22
                              : 27;
                          final labelColor = widget.enabled
                              ? foreground
                              : foreground.withValues(alpha: 0.4);
                          if (icon != null && onlyIcon) {
                            return Icon(
                              icon,
                              size: iconSize,
                              color: widget.enabled
                                  ? iconColor
                                  : foreground.withValues(alpha: 0.35),
                            );
                          }
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (icon != null) ...<Widget>[
                                Icon(
                                  icon,
                                  size: iconSize,
                                  color: widget.enabled
                                      ? iconColor
                                      : foreground.withValues(alpha: 0.35),
                                ),
                                if (widget.label.trim().isNotEmpty) ...<Widget>[
                                  SizedBox(
                                    height: constraints.maxHeight < 56 ? 3 : 5,
                                  ),
                                  Text(
                                    widget.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      height: 1.15,
                                      color: labelColor,
                                    ),
                                  ),
                                ],
                              ] else
                                Text(
                                  widget.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: isShortLabel
                                        ? (constraints.maxHeight < 52 ? 18 : 24)
                                        : (constraints.maxHeight < 52
                                              ? 12
                                              : 14),
                                    fontWeight: FontWeight.w700,
                                    height: 1.15,
                                    color: labelColor,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    final result = widget.compact
        ? Tooltip(message: widget.label, child: tile)
        : tile;
    // Einzelne Tasten beim Tippen/Scrollen isoliert neu zeichnen.
    return RepaintBoundary(child: result);
  }
}
