import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';

/// Hinweis auf fehlende IR-Hardware.
///
/// Erscheint ausschließlich dann, wenn die Hardware-Prüfung abgeschlossen ist
/// und das Gerät tatsächlich keinen IR-Blaster besitzt. Während der Prüfung
/// und auf Geräten mit IR-Blaster bleibt der Bereich leer.
class IrHardwareBanner extends ConsumerWidget {
  const IrHardwareBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info = ref.watch(hardwareInfoProvider).value;
    if (info == null || info.hasIrEmitter) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.sensors_off, size: 20, color: scheme.onErrorContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Kein IR-Blaster gefunden – auf diesem Gerät können keine IR-Signale gesendet werden.',
              style: TextStyle(
                color: scheme.onErrorContainer,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
