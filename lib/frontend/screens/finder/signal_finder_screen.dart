import 'package:material_ui/material_ui.dart';

import '../../widgets/coming_soon.dart';

/// Platzhalter – wird durch den Signal-Finder ersetzt.
class SignalFinderScreen extends StatelessWidget {
  const SignalFinderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoonScreen(
      title: 'Signal-Finder',
      icon: Icons.sensors,
      message: 'Der Signal-Finder wird im nächsten Schritt ergänzt.',
    );
  }
}
