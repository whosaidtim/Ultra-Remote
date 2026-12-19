import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Auswahlraster für Symbole (Räume, Geräte, Tasten, Makros).
class IconPickerGrid extends StatelessWidget {
  final List<IconOption> options;
  final String? selectedKey;
  final ValueChanged<String?> onChanged;

  /// Wenn `true`, kann „Kein Symbol“ (`null`) gewählt werden.
  final bool allowNone;

  const IconPickerGrid({
    super.key,
    required this.options,
    required this.selectedKey,
    required this.onChanged,
    this.allowNone = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = <IconOption?>[
      if (allowNone) null,
      ...options,
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: <Widget>[
        for (final option in entries)
          _IconChoice(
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
      ],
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
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: selected ? scheme.primaryContainer : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: Icon(
              option?.icon ?? Icons.block,
              size: 24,
              color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
