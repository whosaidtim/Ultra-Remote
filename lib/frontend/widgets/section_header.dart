import 'package:material_ui/material_ui.dart';

/// Überschrift eines Bereichs mit Anzahl und optionaler Aktion (z. B.
/// Sortier-Menü).
class SectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final Widget? trailing;

  /// Oberer Abstand zur vorherigen Sektion/Bereich (Standard 18;
  /// für die erste Sektion unter der AppBar kleiner).
  final double topPadding;

  const SectionHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
    this.topPadding = 18,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, topPadding, 12, 6),
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.1),
          ),
          if (count != null) ...<Widget>[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}
