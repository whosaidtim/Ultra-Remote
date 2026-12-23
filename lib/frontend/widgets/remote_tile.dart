import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/models/remote_device.dart';
import '../providers/app_providers.dart';
import '../theme/themed_device_icons.dart';
import '../utils/haptics.dart';

/// Listeneintrag für eine Fernbedienung (Startbildschirm, Raum, Auswahl).
class RemoteTile extends ConsumerWidget {
  final RemoteDevice remote;
  final VoidCallback onTap;

  /// Wenn gesetzt, erscheint rechts eine Anheft-Schaltfläche.
  final VoidCallback? onToggleFavorite;

  /// Wenn gesetzt, erscheint rechts ein Menü-Knopf.
  final VoidCallback? onMenu;

  /// Zusätzliches Element ganz rechts (z. B. Drag-Griff beim Sortieren).
  final Widget? trailing;

  /// Zeigt bei Favoriten einen gelb-orangen Stern rechts (Markierung
  /// in der gemeinsamen Startliste statt Pin-Knopf).
  final bool showFavoriteStar;

  /// Zeigt statt „Startbildschirm“ den Raumnamen an (für gemischte Listen).
  final String? subtitleOverride;
  final bool selected;
  final VoidCallback? onSelect;

  const RemoteTile({
    super.key,
    required this.remote,
    required this.onTap,
    this.onToggleFavorite,
    this.onMenu,
    this.trailing,
    this.showFavoriteStar = false,
    this.subtitleOverride,
    this.selected = false,
    this.onSelect,
  });

  String get _subtitle {
    if (subtitleOverride != null) return subtitleOverride!;
    final parts = <String>[remote.category.label];
    if (remote.brand != null && remote.brand!.isNotEmpty) {
      parts.add(remote.brand!);
    }
    if (remote.model != null && remote.model!.isNotEmpty) {
      parts.add(remote.model!);
    }
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    // Dynamic Colors folgen der Einstellung; solange die Einstellungen noch
    // laden, liefert der Provider die Standardwerte (aktiviert).
    final useDynamicColor = ref
        .watch(effectiveSettingsProvider)
        .dynamicColorEnabled;
    final hasActions =
        onMenu != null || onToggleFavorite != null || trailing != null;

    // RepaintBoundary isoliert das Neuzeichnen einzelner Zeilen beim Scrollen.
    return RepaintBoundary(
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        color: selected ? scheme.secondaryContainer : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Haptics.tap();
            if (onSelect != null) {
              onSelect!();
            } else {
              onTap();
            }
          },
          onLongPress: onSelect != null ? null : onMenu,
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 10, hasActions ? 6 : 14, 10),
            child: Row(
              children: <Widget>[
                // Führendes Geräte-Symbol als ThemeIcon in der bisherigen
                // Box-Größe. Die Fernbedienung hat keine eigene Farbe, daher
                // bleibt die Gerätefarbe null und nur die Kategorie zählt.
                ThemeIcon(
                  iconKey: remote.iconKey,
                  category: remote.category,
                  size: 44,
                  useDynamicColor: useDynamicColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        remote.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (showFavoriteStar && remote.isFavorite)
                  if (onToggleFavorite != null)
                    // Stern antippen hebt den Favoriten direkt auf.
                    IconButton(
                      tooltip: 'Anheftung lösen',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 34,
                      ),
                      onPressed: () {
                        Haptics.tap();
                        onToggleFavorite!();
                      },
                      icon: const Icon(
                        Icons.star,
                        size: 20,
                        color: Color(0xFFFFB300),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: Tooltip(
                        message: 'Favorit',
                        child: Icon(
                          Icons.star,
                          size: 18,
                          color: const Color(0xFFFFB300),
                        ),
                      ),
                    ),
                // Mit Stern-Markierung ersetzt der Stern den Pin-Knopf
                // (er löst die Anheftung direkt aus).
                if (onToggleFavorite != null && !showFavoriteStar)
                  IconButton(
                    tooltip: remote.isFavorite
                        ? 'Anheftung lösen'
                        : 'Oben anheften',
                    onPressed: () {
                      Haptics.tap();
                      onToggleFavorite!();
                    },
                    icon: Icon(
                      remote.isFavorite
                          ? Icons.push_pin
                          : Icons.push_pin_outlined,
                      size: 21,
                      color: remote.isFavorite
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                if (onMenu != null)
                  IconButton(
                    tooltip: 'Aktionen',
                    onPressed: () {
                      Haptics.tap();
                      onMenu!();
                    },
                    icon: Icon(
                      Icons.more_vert,
                      size: 22,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
