import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/catalog/catalog_repository.dart';
import '../../../backend/models/app_settings.dart';
import '../../../backend/platform/ir_transmitter.dart';
import '../../providers/app_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/haptics.dart';
import '../../widgets/demo_banner.dart';

/// Einstellungen: Darstellung, IR-Blaster/Demo-Modus, Daten und Über.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(effectiveSettingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final hardwareAsync = ref.watch(hardwareInfoProvider);
    final gateway = ref.watch(irGatewayProvider);
    final catalog = ref.watch(catalogRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: <Widget>[
          const DemoModeBanner(),

          // -------------------------------------------------------------
          // Darstellung
          // -------------------------------------------------------------
          _SectionCard(
            title: 'Darstellung',
            children: <Widget>[
              const _Label('Design'),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<AppThemePreference>(
                  showSelectedIcon: false,
                  segments: const <ButtonSegment<AppThemePreference>>[
                    ButtonSegment<AppThemePreference>(
                      value: AppThemePreference.system,
                      icon: Icon(Icons.brightness_auto_outlined),
                      label: Text('System'),
                    ),
                    ButtonSegment<AppThemePreference>(
                      value: AppThemePreference.light,
                      icon: Icon(Icons.light_mode_outlined),
                      label: Text('Hell'),
                    ),
                    ButtonSegment<AppThemePreference>(
                      value: AppThemePreference.dark,
                      icon: Icon(Icons.dark_mode_outlined),
                      label: Text('Dunkel'),
                    ),
                  ],
                  selected: <AppThemePreference>{settings.themePreference},
                  onSelectionChanged: (selection) {
                    Haptics.tap();
                    controller.apply(
                      (current) => current.copyWith(themePreference: selection.first),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dynamic Colors (Material You)'),
                subtitle: const Text(
                  'Farben aus dem Hintergrundbild übernehmen (Android 12+). '
                  'Ohne Unterstützung greift die Akzentfarbe.',
                ),
                value: settings.dynamicColorEnabled,
                onChanged: (value) {
                  Haptics.tap();
                  controller.apply(
                    (current) => current.copyWith(dynamicColorEnabled: value),
                  );
                },
              ),
              const SizedBox(height: 4),
              const _Label('Akzentfarbe (Fallback)'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (var i = 0; i < kSeedColors.length; i++)
                    Tooltip(
                      message: kSeedColors[i].name,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          Haptics.tap();
                          controller.apply(
                            (current) => current.copyWith(seedColorIndex: i),
                          );
                        },
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: kSeedColors[i].color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: settings.seedColorIndex == i
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: settings.seedColorIndex == i
                              ? const Icon(Icons.check, size: 18, color: Colors.white)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Haptisches Feedback'),
                subtitle: const Text('Kurze Vibration bei Tastendruck und wichtigen Aktionen'),
                value: settings.hapticsEnabled,
                onChanged: (value) {
                  controller.apply(
                    (current) => current.copyWith(hapticsEnabled: value),
                  );
                  Haptics.enabled = value;
                  if (value) Haptics.tap();
                },
              ),
            ],
          ),

          // -------------------------------------------------------------
          // IR-Blaster & Demo-Modus
          // -------------------------------------------------------------
          _SectionCard(
            title: 'IR-Blaster & Demo-Modus',
            children: <Widget>[
              _HardwareStatus(hardwareAsync: hardwareAsync, gateway: gateway),
              const SizedBox(height: 12),
              const _Label('Demo-Modus'),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<DemoModePreference>(
                  showSelectedIcon: false,
                  segments: const <ButtonSegment<DemoModePreference>>[
                    ButtonSegment<DemoModePreference>(
                      value: DemoModePreference.auto,
                      label: Text('Automatisch'),
                    ),
                    ButtonSegment<DemoModePreference>(
                      value: DemoModePreference.on,
                      label: Text('Immer an'),
                    ),
                    ButtonSegment<DemoModePreference>(
                      value: DemoModePreference.off,
                      label: Text('Aus'),
                    ),
                  ],
                  selected: <DemoModePreference>{settings.demoMode},
                  onSelectionChanged: (selection) {
                    Haptics.tap();
                    controller.apply(
                      (current) => current.copyWith(demoMode: selection.first),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _demoModeExplanation(settings.demoMode),
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Haptics.tap();
                    ref.invalidate(hardwareInfoProvider);
                  },
                  icon: const Icon(Icons.refresh),
                  label: const Text('Hardware erneut prüfen'),
                ),
              ),
            ],
          ),

          // -------------------------------------------------------------
          // Daten & Backup
          // -------------------------------------------------------------
          _SectionCard(
            title: 'Daten & Backup',
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.import_export),
                title: const Text('Import, Export & Teilen'),
                subtitle: const Text('.ultraremote-Dateien und Flipper-.ir-Import'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Haptics.tap();
                  context.push('/exchange');
                },
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.storage_outlined),
                title: const Text('Gerätedatenbank'),
                subtitle: Text(
                  catalog == null
                      ? 'Katalog nicht verfügbar'
                      : _catalogSummary(catalog),
                ),
              ),
            ],
          ),

          // -------------------------------------------------------------
          // Über
          // -------------------------------------------------------------
          _SectionCard(
            title: 'Über',
            children: <Widget>[
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.settings_remote),
                title: Text('Ultra Remote'),
                subtitle: Text('Version 1.0.0 · Lizenz GPL-3.0'),
              ),
              const Divider(),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.menu_book_outlined),
                title: Text('Datenquellen'),
                subtitle: Text(
                  'Flipper-IRDB (CC0-1.0) · Protokolle inspiriert von '
                  'android-ir-blaster · TV-Killer-Daten aus tvkill (beide GPL-3.0)',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _catalogSummary(CatalogRepository catalog) {
    try {
      final stats = catalog.getStats();
      return '${stats.brandCount} Marken · ${stats.deviceCount} Geräte · '
          '${stats.signalCount} Signale (Flipper-IRDB, CC0)';
    } catch (_) {
      return 'Katalog nicht verfügbar';
    }
  }

  static String _demoModeExplanation(DemoModePreference preference) {
    switch (preference) {
      case DemoModePreference.auto:
        return 'Empfohlen: Ist ein IR-Blaster vorhanden, wird echt gesendet. '
            'Ohne IR-Blaster werden Signale nur simuliert.';
      case DemoModePreference.on:
        return 'Alle Sendevorgänge werden simuliert – auch auf Geräten mit '
            'IR-Blaster. Praktisch zum Ausprobieren.';
      case DemoModePreference.off:
        return 'Der Demo-Modus ist ausgeschaltet. Ohne IR-Blaster schlagen '
            'Sendeversuche mit einer Fehlermeldung fehl.';
    }
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
                letterSpacing: 0.2,
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String text;

  const _Label(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _HardwareStatus extends StatelessWidget {
  final AsyncValue<IrHardwareInfo> hardwareAsync;
  final IrGateway gateway;

  const _HardwareStatus({required this.hardwareAsync, required this.gateway});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: hardwareAsync.when(
        loading: () => const Row(
          children: <Widget>[
            SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            SizedBox(width: 12),
            Text('IR-Hardware wird geprüft …'),
          ],
        ),
        error: (error, stack) => const Row(
          children: <Widget>[
            Icon(Icons.error_outline),
            SizedBox(width: 10),
            Expanded(child: Text('IR-Hardware konnte nicht geprüft werden.')),
          ],
        ),
        data: (info) {
          final ranges = info.carrierRanges.isEmpty
              ? ''
              : ' · Frequenzen: ${info.carrierRanges.map((r) => '${(r.minHz / 1000).toStringAsFixed(0)}–${(r.maxHz / 1000).toStringAsFixed(0)} kHz').join(', ')}';
          return Row(
            children: <Widget>[
              Icon(
                info.hasIrEmitter ? Icons.sensors : Icons.sensors_off,
                color: info.hasIrEmitter ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      info.hasIrEmitter ? 'IR-Blaster vorhanden' : 'Kein IR-Blaster erkannt',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info.hasIrEmitter
                          ? 'ConsumerIrManager ist bereit$ranges'
                          : 'Dieses Gerät meldet keinen Infrarotsender.',
                      style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (gateway.isDemoMode)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Demo',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.onTertiaryContainer,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
