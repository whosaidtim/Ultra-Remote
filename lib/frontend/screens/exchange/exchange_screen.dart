import 'package:material_ui/material_ui.dart';

import '../../widgets/coming_soon.dart';

/// Platzhalter – wird durch Import/Export/Teilen ersetzt.
class ExchangeScreen extends StatelessWidget {
  const ExchangeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoonScreen(
      title: 'Import & Export',
      icon: Icons.import_export,
      message: 'Import, Export und Teilen werden im nächsten Schritt ergänzt.',
    );
  }
}
