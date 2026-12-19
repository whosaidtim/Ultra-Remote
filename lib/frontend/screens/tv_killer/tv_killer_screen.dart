import 'package:material_ui/material_ui.dart';

import '../../widgets/coming_soon.dart';

/// Platzhalter – wird durch den TV-Killer-Modus ersetzt.
class TvKillerScreen extends StatelessWidget {
  const TvKillerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoonScreen(
      title: 'TV-Killer',
      icon: Icons.power_settings_new,
      message: 'Der TV-Killer-Modus wird im nächsten Schritt ergänzt.',
    );
  }
}
