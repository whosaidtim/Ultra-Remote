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

  const IrButtonTile({
    super.key,
    required this.label,
    required this.iconKey,
    required this.onTap,
    this.onLongPress,
    this.accent = false,
    this.compact = false,
    this.enabled = true,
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
    final background = widget.accent ? scheme.errorContainer : scheme.surfaceContainerHigh;
    final foreground = widget.accent ? scheme.onErrorContainer : scheme.onSurface;
    final iconColor = widget.accent ? scheme.onErrorContainer : scheme.primary;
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
          color: widget.enabled ? background : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(widget.compact ? 18 : 22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTapDown: widget.enabled ? (_) => _setPressed(true) : null,
            onTapUp: widget.enabled ? (_) => _setPressed(false) : null,
            onTapCancel: widget.enabled ? () => _setPressed(false) : null,
            onTap: widget.enabled ? widget.onTap : null,
            onLongPress: widget.enabled ? widget.onLongPress : null,
            splashColor: widget.accent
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
                            : scheme.onSurface.withValues(alpha: 0.3),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (icon != null) ...<Widget>[
                            Icon(
                              icon,
                              size: 27,
                              color: widget.enabled
                                  ? iconColor
                                  : scheme.onSurface.withValues(alpha: 0.3),
                            ),
                            if (widget.label.trim().isNotEmpty) ...<Widget>[
                              const SizedBox(height: 5),
                              Text(
                                widget.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.15,
                                  color: widget.enabled
                                      ? foreground
                                      : scheme.onSurface.withValues(alpha: 0.35),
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
                                fontSize: isShortLabel ? 24 : 14,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                                color: widget.enabled
                                    ? foreground
                                    : scheme.onSurface.withValues(alpha: 0.35),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    final result = widget.compact ? Tooltip(message: widget.label, child: tile) : tile;
    // Einzelne Tasten beim Tippen/Scrollen isoliert neu zeichnen.
    return RepaintBoundary(child: result);
  }
}
