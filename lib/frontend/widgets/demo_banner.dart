import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';

/// Hinweisleiste für den Demo-Modus bzw. fehlende IR-Hardware.
///
/// Erscheint nur, wenn kein IR-Blaster vorhanden ist oder der Demo-Modus in
/// den Einstellungen erzwungen wurde.
class DemoModeBanner extends ConsumerWidget {
  const DemoModeBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gateway = ref.watch(irGatewayProvider);
    if (gateway.hasIrHardware && !gateway.isDemoForced) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final String message;
    final Color background;
    final Color foreground;
    if (gateway.isDemoForced) {
      message = 'Demo-Modus aktiv: Signale werden nur simuliert (in den Einstellungen erzwungen).';
      background = scheme.secondaryContainer;
      foreground = scheme.onSecondaryContainer;
    } else if (gateway.isDemoMode) {
      message = 'Kein IR-Blaster erkannt – Demo-Modus: Signale werden nur simuliert.';
      background = scheme.tertiaryContainer;
      foreground = scheme.onTertiaryContainer;
    } else {
      message = 'Kein IR-Blaster gefunden: Senden ist nicht möglich. Aktiviere in den Einstellungen den Demo-Modus.';
      background = scheme.errorContainer;
      foreground = scheme.onErrorContainer;
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.science_outlined, size: 20, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: foreground, fontSize: 13, fontWeight: FontWeight.w500),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: foreground),
            onPressed: () => context.go('/settings'),
            child: const Text('Einstellungen'),
          ),
        ],
      ),
    );
  }
}
