import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../dialogs/common_dialogs.dart';
import '../../dialogs/import_dialog.dart';
import '../../providers/app_providers.dart';
import '../../utils/haptics.dart';

/// Rahmen der App mit der unteren Navigationsleiste (4 Hauptbereiche).
///
/// Makros ist kein eigener Tab mehr und wird über den Startbildschirm als
/// Root-Route geöffnet. Kümmert sich außerdem um eingehende Importdateien:
/// Beim Start und bei neuen Intents (Datei angetippt oder geteilt) wird
/// das Format automatisch erkannt (Ultra Remote, IR-Blaster/iodn oder
/// Flipper-`.ir`) und der passende Import-Flow angezeigt.
class AppShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const AppShell({super.key, required this.navigationShell});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const List<NavigationDestination> _destinations = <NavigationDestination>[
    NavigationDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: 'Start',
    ),
    NavigationDestination(
      icon: Icon(Icons.sensors_outlined),
      selectedIcon: Icon(Icons.sensors),
      label: 'Finder',
    ),
    NavigationDestination(
      icon: Icon(Icons.power_settings_new_outlined),
      selectedIcon: Icon(Icons.power_settings_new),
      label: 'TV-Killer',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      selectedIcon: Icon(Icons.settings),
      label: 'Einstellungen',
    ),
  ];

  bool _checking = false;

  @override
  void initState() {
    super.initState();
    ref.read(fileIntentChannelProvider).setIncomingHandler(_checkIncomingImport);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkIncomingImport());
  }

  Future<void> _checkIncomingImport() async {
    if (_checking || !mounted) return;
    _checking = true;
    try {
      final incoming = await ref.read(fileIntentChannelProvider).getPendingImport();
      if (incoming == null || !mounted) return;
      if (incoming.hasError) {
        await showInfoDialog(
          context,
          title: 'Datei konnte nicht gelesen werden',
          message: incoming.error ?? 'Unbekannter Fehler beim Lesen der Datei.',
        );
        return;
      }
      final content = incoming.content;
      if (content == null) return;
      // Smart-Flow statt direkter Ultra-Remote-Vorschau, damit auch
      // geteilte/angetippte IR-Blaster- (iodn) und Flipper-Dateien
      // erkannt und passend importiert werden.
      await showDetectedImportDialog(
        context,
        ref,
        fileName: incoming.name,
        content: content,
      );
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        destinations: _destinations,
        onDestinationSelected: (index) {
          Haptics.tap();
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}
