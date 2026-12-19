import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/models/sort_mode.dart';
import '../../backend/models/sort_setting.dart';
import '../providers/app_providers.dart';
import '../providers/home_providers.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';

/// Sortier-Menü für eine Kategorie (Startbildschirm oder Raum).
///
/// Bietet A–Z, Z–A und benutzerdefinierte Reihenfolge (Drag & Drop) an.
/// [currentOrder] liefert die aktuell sichtbare Reihenfolge der IDs; sie wird
/// beim ersten Wechsel auf „Benutzerdefiniert“ als Startreihenfolge übernommen.
class SortMenuButton extends ConsumerWidget {
  final String scopeKey;
  final List<String> Function()? currentOrder;
  final bool showLabel;

  const SortMenuButton({
    super.key,
    required this.scopeKey,
    this.currentOrder,
    this.showLabel = false,
  });

  static IconData iconFor(SortMode mode) {
    switch (mode) {
      case SortMode.az:
        return Icons.sort_by_alpha;
      case SortMode.za:
        return Icons.sort_by_alpha;
      case SortMode.custom:
        return Icons.drag_indicator;
    }
  }

  Future<void> _select(
    BuildContext context,
    WidgetRef ref,
    SortSetting setting,
    SortMode mode,
  ) async {
    Haptics.tap();
    if (mode == setting.mode) return;
    final repository = ref.read(sortRepositoryProvider);
    try {
      if (mode == SortMode.custom &&
          setting.customOrder.isEmpty &&
          currentOrder != null) {
        await repository.saveCustomOrderAndActivate(
          scopeKey,
          List<String>.of(currentOrder!()),
        );
      } else {
        await repository.setMode(scopeKey, mode);
      }
      if (context.mounted) {
        final hint = mode == SortMode.custom
            ? 'Sortierung: Benutzerdefiniert – Reihenfolge per Ziehen am Griff ändern.'
            : 'Sortierung: ${mode.label}';
        showAppSnackBar(context, hint);
      }
    } on ArgumentError catch (error) {
      if (context.mounted) {
        showAppSnackBar(context, '${error.message}', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setting = ref.watch(sortSettingProvider(scopeKey)).value ??
        SortSetting(scopeKey: scopeKey);
    final scheme = Theme.of(context).colorScheme;

    return PopupMenuButton<SortMode>(
      tooltip: 'Sortierung: ${setting.mode.label}',
      initialValue: setting.mode,
      position: PopupMenuPosition.under,
      onSelected: (mode) => _select(context, ref, setting, mode),
      itemBuilder: (context) => <PopupMenuEntry<SortMode>>[
        const PopupMenuItem<SortMode>(
          enabled: false,
          height: 36,
          child: Text('Sortierung', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        for (final mode in SortMode.values)
          PopupMenuItem<SortMode>(
            value: mode,
            child: Row(
              children: <Widget>[
                Icon(
                  mode == SortMode.custom ? Icons.drag_indicator : mode == SortMode.az ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(mode.label)),
                if (setting.mode == mode) Icon(Icons.check, size: 18, color: scheme.primary),
              ],
            ),
          ),
      ],
      child: showLabel
          ? Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(iconFor(setting.mode), size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    setting.mode.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            )
          : Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(Icons.sort, size: 22, color: scheme.onSurfaceVariant),
            ),
    );
  }
}
