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

  const IrButtonTile({
    super.key,
    required this.label,
    required this.iconKey,
    required this.onTap,
    this.onLongPress,
    this.accent = false,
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

    return Semantics(
      button: true,
      label: 'Taste ${widget.label}',
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            splashColor: widget.accent
                ? scheme.onErrorContainer.withValues(alpha: 0.12)
                : scheme.primary.withValues(alpha: 0.12),
            highlightColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (icon != null) ...<Widget>[
                      Icon(icon, size: 27, color: iconColor),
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
                            color: foreground,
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
                          color: foreground,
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
  }
}
