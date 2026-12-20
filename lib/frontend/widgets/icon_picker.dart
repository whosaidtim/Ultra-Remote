import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Auswahlraster für Symbole (Räume, Geräte, Tasten, Makros).
///
/// Das Raster ist höhenbegrenzt und scrollt intern, damit es auch bei vielen
/// Symbolen die umgebenden Dialoge nicht sprengt. Es eignet sich daher auch
/// für die Einbettung in bereits scrollbaren Ansichten (z. B.
/// `SingleChildScrollView` oder `ListView`), weil es seine Höhe selbst
/// begrenzt.
class IconPickerGrid extends StatelessWidget {
  final List<IconOption> options;
  final String? selectedKey;
  final ValueChanged<String?> onChanged;

  /// Wenn `true`, kann „Kein Symbol“ (`null`) gewählt werden.
  final bool allowNone;

  /// Maximale Höhe des Rasters in dp; darüber hinaus wird intern gescrollt.
  /// Bei weniger Symbolen schrumpft das Raster auf die benötigte Höhe.
  final double maxHeight;

  /// Feste Spaltenanzahl. Wenn `null` (Standard), wird die Anzahl aus der
  /// verfügbaren Breite so berechnet, dass die Zellen etwa 48 dp breit sind.
  final int? crossAxisCount;

  const IconPickerGrid({
    super.key,
    required this.options,
    required this.selectedKey,
    required this.onChanged,
    this.allowNone = false,
    this.maxHeight = 240,
    this.crossAxisCount,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = <IconOption?>[if (allowNone) null, ...options];
    const cellSize = 48.0;
    const spacing = 8.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final hasBoundedWidth = width.isFinite && width > 0;
        final columns = crossAxisCount != null
            ? math.max(1, crossAxisCount!)
            : hasBoundedWidth
            ? math.max(1, ((width + spacing) / (cellSize + spacing)).floor())
            : 6;
        // Tatsächliche (quadratische) Zellgröße aus Breite und Spalten,
        // damit die benötigte Höhe bei wenigen Symbolen exakt passt.
        final cellExtent = hasBoundedWidth
            ? (width - spacing * (columns - 1)) / columns
            : cellSize;
        final effectiveCellExtent = cellExtent > 0 ? cellExtent : cellSize;
        final rows = entries.isEmpty
            ? 0
            : (entries.length + columns - 1) ~/ columns;
        final contentHeight = rows == 0
            ? 0.0
            : rows * effectiveCellExtent + (rows - 1) * spacing;
        final height = math.min(contentHeight, maxHeight);
        return SizedBox(
          height: height,
          child: GridView.builder(
            itemCount: entries.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: spacing,
              mainAxisSpacing: spacing,
              childAspectRatio: 1,
            ),
            itemBuilder: (context, index) {
              final option = entries[index];
              return RepaintBoundary(
                key: ValueKey<String>(option?.key ?? '__none__'),
                child: _IconChoice(
                  option: option,
                  selected: option == null
                      ? selectedKey == null
                      : selectedKey == option.key,
                  scheme: scheme,
                  onTap: () {
                    Haptics.tap();
                    onChanged(option?.key);
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _IconChoice extends StatelessWidget {
  final IconOption? option;
  final bool selected;
  final ColorScheme scheme;
  final VoidCallback onTap;

  const _IconChoice({
    required this.option,
    required this.selected,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final label = option?.label ?? 'Kein Symbol';
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          // Füllt die quadratische Grid-Zelle (~48 dp) vollständig aus.
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: Center(
              child: Icon(
                option?.icon ?? Icons.block,
                size: 24,
                color: selected
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
