import 'package:material_ui/material_ui.dart';

/// Dezentes Pill-Label für die Herkunft eines Datenbank-Geräts
/// (z. B. „Flipper-IRDB“).
///
/// Ein leerer (oder nur aus Leerzeichen bestehender) [label] zeigt
/// nichts an (`SizedBox.shrink`), damit Aufrufer die Quelle optional
/// mitgeben können, ohne selbst auf Leere zu prüfen.
class SourceBadge extends StatelessWidget {
  final String label;

  const SourceBadge({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final text = label.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: scheme.onSecondaryContainer,
        ),
      ),
    );
  }
}
