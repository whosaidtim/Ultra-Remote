import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../../../backend/catalog/catalog_addon_store.dart';
import '../../../backend/catalog/catalog_repository.dart';
import '../../../backend/catalog/catalog_update_service.dart';
import '../../../backend/models/app_settings.dart';
import '../../../backend/platform/ir_transmitter.dart';
import '../../../backend/util/formatting.dart';
import '../../dialogs/common_dialogs.dart';
import '../../providers/app_providers.dart';
import '../../providers/catalog_addon_providers.dart';
import '../../providers/trash_providers.dart';
import '../../theme/app_theme.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';

/// Einstellungen: Darstellung, Daten & Backup und Über (Version,
/// Datenquellen, IR-Hardware).
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(effectiveSettingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final hardwareAsync = ref.watch(hardwareInfoProvider);
    final catalog = ref.watch(catalogRepositoryProvider);
    final trashCount = ref.watch(trashedRemotesCountProvider).value;

    return Scaffold(
      appBar: AppBar(title: const Text('Einstellungen')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: <Widget>[
          const IrHardwareBanner(),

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
              // Kompakte Zeilenhöhe: vertikal eng, aber mind. 52 dp für Touch.
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 4,
                minTileHeight: 52,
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
              const SizedBox(height: 8),
              const _Label('Akzentfarbe (Fallback)'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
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
                minVerticalPadding: 4,
                minTileHeight: 52,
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
          // Daten & Backup
          // -------------------------------------------------------------
          _SectionCard(
            title: 'Daten & Backup',
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 4,
                minTileHeight: 52,
                leading: const Icon(Icons.import_export),
                title: const Text('Import & Export'),
                subtitle: const Text('Sichern und importieren von Fernbedienungen'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Haptics.tap();
                  context.push('/exchange');
                },
              ),
            ],
          ),

          // -------------------------------------------------------------
          // Datenbanken (Flipper-IRDB mit Update + Zusatzdatenbanken)
          // -------------------------------------------------------------
          const _DatabasesSection(),

          // -------------------------------------------------------------
          // Papierkorb
          // -------------------------------------------------------------
          _SectionCard(
            title: 'Papierkorb',
            children: <Widget>[
              ListTile(
                contentPadding: EdgeInsets.zero,
                minVerticalPadding: 4,
                minTileHeight: 52,
                leading: const Icon(Icons.delete_outline),
                title: const Text('Papierkorb'),
                subtitle: Text(
                  trashCount == null || trashCount == 0
                      ? 'Leer'
                      : trashCount == 1
                          ? '1 gelöschte Fernbedienung'
                          : '$trashCount gelöschte Fernbedienungen',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Haptics.tap();
                  context.push('/trash');
                },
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
                minVerticalPadding: 4,
                minTileHeight: 52,
                leading: Icon(Icons.settings_remote),
                title: Text('Ultra Remote'),
                subtitle: Text('Version 1.0.0'),
              ),
              // Gleichmäßiges Raster: 12 dp um jeden Divider, Blöcke ohne
              // eigenes Außenpadding (siehe _DataSourcesBlock/_HardwareOverview).
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _DataSourcesBlock(catalog: catalog),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              _HardwareOverview(
                hardwareAsync: hardwareAsync,
                onRefresh: () {
                  Haptics.tap();
                  ref.invalidate(hardwareInfoProvider);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Zeile der gebündelten Flipper-IRDB in der Karte „Datenbanken“:
/// Titel „Flipper-IRDB“, Untertitel mit Stand-Datum und Gerätezahl,
/// rechts der Aktualisieren-Button (während des Laufs Spinner).
/// Ohne Katalog-Repository „Einrichten“ (Download + lokaler Aufbau).
class _FlipperDatabaseTile extends ConsumerStatefulWidget {
  const _FlipperDatabaseTile();

  @override
  ConsumerState<_FlipperDatabaseTile> createState() =>
      _FlipperDatabaseTileState();
}

class _FlipperDatabaseTileState extends ConsumerState<_FlipperDatabaseTile> {
  bool _busy = false;

  /// Untertitel mit Stand-Datum und Gerätezahl (Fallback: Version,
  /// wenn kein Baudatum lesbar ist); ohne Repository einrichtbar
  /// („Einrichten“), bei Lesefehlern „Nicht verfügbar“ (Button dann
  /// deaktiviert).
  (String, bool) _subtitleAndAvailability(CatalogRepository? repository) {
    if (repository == null) {
      return ('Noch nicht eingerichtet – tippen zum Herunterladen', true);
    }
    try {
      final stats = repository.getStats();
      final builtAt = DateTime.tryParse(stats.builtAt);
      final stand = builtAt == null
          ? 'Version ${repository.catalogVersion}'
          : 'Stand vom ${_formatDate(builtAt)}';
      // Gerätezahl in eigener Zeile, damit der Update-Button
      // daneben nichts abschneidet.
      return ('$stand\n${formatCount(stats.deviceCount)} Geräte', true);
    } catch (_) {
      return ('Nicht verfügbar', false);
    }
  }

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}.'
      '${date.month.toString().padLeft(2, '0')}.${date.year}';

  Future<void> _runUpdate() async {
    if (_busy) return;
    final repository = ref.read(catalogRepositoryProvider);
    final needsSetup = repository == null;
    Haptics.tap();
    final confirmed = await showConfirmDialog(
      context,
      title: needsSetup
          ? 'Gerätedatenbank einrichten?'
          : 'Gerätedatenbank aktualisieren?',
      message: needsSetup
          ? 'Die Gerätedatenbank (Flipper-IRDB, ca. 21 MB) wird aus dem '
                'Internet heruntergeladen und lokal aufgebaut.'
          : 'Die neueste Gerätedatenbank (~10 MB) wird aus dem Internet '
                'heruntergeladen und ersetzt die aktuelle. Bestehende '
                'Fernbedienungen bleiben erhalten.',
      confirmLabel: needsSetup ? 'Einrichten' : 'Aktualisieren',
      cancelLabel: 'Abbrechen',
      destructive: false,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final directory = await getApplicationSupportDirectory();
      if (!mounted) return;
      if (needsSetup) {
        // Noch keine Datenbank eingerichtet: herunterladen, lokal
        // aufbauen und das fertige Repository setzen.
        final installed =
            await CatalogUpdateService(directory).downloadAndInstall();
        if (!mounted) return;
        ref.read(catalogRepositoryProvider.notifier).state = installed;
        if (!mounted) return;
        // Version/Gerätezahl nach dem Setzen aus dem Repository lesen.
        int? deviceCount;
        try {
          deviceCount = installed.getStats().deviceCount;
        } catch (_) {
          deviceCount = null;
        }
        showAppSnackBar(
          context,
          deviceCount == null
              ? 'Gerätedatenbank eingerichtet: Version ${installed.catalogVersion}.'
              : 'Gerätedatenbank eingerichtet: Version ${installed.catalogVersion} '
                    '(${formatCount(deviceCount)} Geräte).',
        );
        return;
      }
      final outcome =
          await CatalogUpdateService(directory).checkAndUpdate(repository);
      if (!mounted) return;
      switch (outcome.status) {
        case CatalogUpdateStatus.updated:
          // Zählt das Outcome keine Geräte, live aus dem Repository lesen.
          int? deviceCount = outcome.stats?.deviceCount;
          if (deviceCount == null) {
            try {
              deviceCount = repository.getStats().deviceCount;
            } catch (_) {
              deviceCount = null;
            }
          }
          showAppSnackBar(
            context,
            deviceCount == null
                ? 'Gerätedatenbank aktualisiert: Version ${outcome.version}.'
                : 'Gerätedatenbank aktualisiert: Version ${outcome.version} '
                    '(${formatCount(deviceCount)} Geräte).',
          );
        case CatalogUpdateStatus.upToDate:
          final builtAt = DateTime.tryParse(
            repository.getStats().builtAt,
          );
          if (builtAt == null) {
            showAppSnackBar(
              context,
              'Gerätedatenbank ist bereits aktuell (Version ${outcome.version}).',
              success: true,
            );
          } else {
            // Zweizeilige Erfolgsmeldung: fette Kopfzeile, darunter
            // das Stand-Datum als normale Zeile.
            showAppSnackBar(
              context,
              'Datenbank bereits aktuell\nStand vom ${_formatDate(builtAt)}',
              success: true,
              content: Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    const TextSpan(
                      text: 'Datenbank bereits aktuell',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    TextSpan(
                      text: '\nStand vom ${_formatDate(builtAt)}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
            );
          }
      }
    } on CatalogUpdateException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        needsSetup
            ? 'Die Gerätedatenbank konnte nicht eingerichtet werden.'
            : 'Die Gerätedatenbank konnte nicht aktualisiert werden.',
        error: true,
      );
    } finally {
      // Nach dem Update Untertitel neu laden: Das Repository wurde intern
      // neu geöffnet, Version/Gerätezahl werden live aus der DB gelesen.
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(catalogRepositoryProvider);
    final (subtitle, available) = _subtitleAndAvailability(repository);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 4,
      minTileHeight: 52,
      leading: const Icon(Icons.storage_outlined),
      title: const Text(
        'Flipper-IRDB',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : FilledButton.tonal(
              onPressed: available ? _runUpdate : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(repository == null ? 'Einrichten' : 'Update'),
            ),
    );
  }
}

/// Karte „Datenbanken“: oben die gebündelten Flipper-IRDB mit
/// Aktualisieren-Button und Stand, darunter (Trennlinie) die
/// Verwaltung optionaler Zusatzdatenbanken (`.ultradb`): Import
/// einer Datei, je Datenbank eine kompakte Zeile mit Aktiv-Schalter
/// und Löschen. Bereits hinzugefügte Fernbedienungen liegen in der
/// eigenen App-Datenbank und bleiben beim Deaktivieren/Entfernen
/// einer Zusatzdatenbank immer erhalten.
class _DatabasesSection extends ConsumerStatefulWidget {
  const _DatabasesSection();

  @override
  ConsumerState<_DatabasesSection> createState() => _DatabasesSectionState();
}

class _DatabasesSectionState extends ConsumerState<_DatabasesSection> {
  bool _importing = false;

  /// ID der Zusatzdatenbank, an der gerade gearbeitet wird (Toggle/Löschen).
  String? _busyAddonId;

  bool get _actionsDisabled => _importing || _busyAddonId != null;

  /// Importiert eine `.ultradb`-Datei in den Store und hängt sie danach über
  /// [refreshCatalogAddons] in die Fassaden-Repository ein.
  Future<void> _importDatabase() async {
    if (_actionsDisabled) return;
    Haptics.tap();
    setState(() => _importing = true);
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Zusatzdatenbank auswählen',
      );
      if (!mounted || files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final store = await ref.read(catalogAddonStoreProvider.future);
      if (!mounted) return;
      final info = await store.importBytes(file.name, bytes);
      await refreshCatalogAddons(ref);
      if (!mounted) return;
      showAppSnackBar(context, 'Zusatzdatenbank „${info.label}“ importiert.');
    } on CatalogAddonException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Die Zusatzdatenbank konnte nicht importiert werden.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Schaltet eine Zusatzdatenbank aktiv/inaktiv und hängt die aktiven
  /// Datenbanken anschließend neu in die Fassaden-Repository ein.
  Future<void> _setEnabled(AddonDatabaseInfo info, bool enabled) async {
    if (_actionsDisabled) return;
    Haptics.tap();
    setState(() => _busyAddonId = info.id);
    try {
      final store = await ref.read(catalogAddonStoreProvider.future);
      await store.setEnabled(info.id, enabled);
      await refreshCatalogAddons(ref);
    } on CatalogAddonException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Die Zusatzdatenbank konnte nicht ${enabled ? 'aktiviert' : 'deaktiviert'} werden.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busyAddonId = null);
    }
  }

  /// Entfernt eine Zusatzdatenbank nach Bestätigung endgültig aus dem Store;
  /// der Refresh ersetzt danach die offene Datenbank in der Fassade durch
  /// die verbleibenden aktiven Datenbanken.
  Future<void> _removeDatabase(AddonDatabaseInfo info) async {
    if (_actionsDisabled) return;
    Haptics.tap();
    final confirmed = await showConfirmDialog(
      context,
      title: 'Zusatzdatenbank entfernen?',
      message: 'Bereits hinzugefügte Fernbedienungen bleiben erhalten. '
          'Die Datenbankdatei wird endgültig gelöscht.',
      confirmLabel: 'Entfernen',
      cancelLabel: 'Abbrechen',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busyAddonId = info.id);
    try {
      final store = await ref.read(catalogAddonStoreProvider.future);
      await store.remove(info.id);
      await refreshCatalogAddons(ref);
      if (!mounted) return;
      showAppSnackBar(context, 'Zusatzdatenbank „${info.label}“ entfernt.');
    } on CatalogAddonException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Die Zusatzdatenbank konnte nicht entfernt werden.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _busyAddonId = null);
    }
  }

  /// Kompakte Zeile für eine importierte Zusatzdatenbank: Datenbank-Symbol,
  /// Label, Geräte-/Markenzahl (plus „Deaktiviert“) sowie Schalter und
  /// Löschen-Button als Trailing-Aktionen.
  Widget _databaseTile(AddonDatabaseInfo info) {
    final busy = _busyAddonId == info.id;
    final title = info.label.trim().isNotEmpty ? info.label : info.fileName;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minVerticalPadding: 4,
      minTileHeight: 52,
      leading: busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: Padding(
                padding: EdgeInsets.all(3),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : const Icon(Icons.storage_outlined),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${formatCount(info.deviceCount)} Geräte · '
        '${formatCount(info.brandCount)} Marken'
        '${info.enabled ? '' : ' · Deaktiviert'}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Switch(
            value: info.enabled,
            onChanged: _actionsDisabled
                ? null
                : (value) {
                    _setEnabled(info, value);
                  },
          ),
          IconButton(
            tooltip: 'Zusatzdatenbank entfernen',
            icon: const Icon(Icons.delete_outline),
            onPressed: _actionsDisabled
                ? null
                : () {
                    _removeDatabase(info);
                  },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final addonsAsync = ref.watch(catalogAddonsProvider);
    final addons = addonsAsync.value;
    return _SectionCard(
      title: 'Datenbanken',
      children: <Widget>[
        const _FlipperDatabaseTile(),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Divider(height: 1),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            'Zusatzdatenbanken',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
              letterSpacing: 0.2,
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          minVerticalPadding: 4,
          minTileHeight: 52,
          leading: const Icon(Icons.upload_file_outlined),
          title: const Text('Datenbank importieren'),
          subtitle: const Text('Zusätzliche Geräte aus einer .ultradb-Datei'),
          trailing: _importing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.chevron_right),
          onTap: _actionsDisabled ? null : _importDatabase,
        ),
        if (addons == null && addonsAsync.hasError)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Zusatzdatenbanken konnten nicht geladen werden.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          )
        else if (addons == null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: <Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Zusatzdatenbanken werden geladen …',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (addons.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Noch keine Zusatzdatenbanken importiert.',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          )
        else
          for (final info in addons) _databaseTile(info),
      ],
    );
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
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 6),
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
              // Symmetrisch und kompakt: 16 dp horizontal, 12 dp oben/unten.
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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

/// Kopfzeile eines Blocks innerhalb der „Über“-Karte (Icon + Titel).
class _BlockHeader extends StatelessWidget {
  final IconData icon;
  final String title;

  const _BlockHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 24,
          child: Icon(icon, size: 22, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

/// Zeigt die Datenquellen mit je einer Zeile (Name + Anzahl).
class _DataSourcesBlock extends StatelessWidget {
  final CatalogRepository? catalog;

  const _DataSourcesBlock({required this.catalog});

  /// Alle geladenen Datenbanken dynamisch: zuerst die gebündelte
  /// Flipper-IRDB, dann jede aktivierte Zusatzdatenbank mit ihrer
  /// echten Gerätezahl aus der Datenbank selbst (nichts hartcodiert).
  List<(String, String)> _sources() {
    final rows = <(String, String)>[];
    final repository = catalog;
    if (repository == null) {
      rows.add(('Flipper-IRDB', 'nicht verfügbar'));
      return rows;
    }
    try {
      for (final source in repository.sourceStats) {
        rows.add((
          source.label,
          '${formatCount(source.deviceCount)} Geräte',
        ));
      }
    } catch (_) {
      rows.add(('Flipper-IRDB', 'nicht verfügbar'));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sources = _sources();
    // Kein Außenpadding: Der Abstand zum Divider wird in der Über-Karte
    // einheitlich mit 12 dp gesetzt.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _BlockHeader(
          icon: Icons.menu_book_outlined,
          title: 'Datenquellen',
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 38),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (var i = 0; i < sources.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 6),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: sources[i].$1,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      TextSpan(
                        text: '  •  ',
                        style: TextStyle(color: scheme.outline),
                      ),
                      TextSpan(
                        text: sources[i].$2,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13.5, height: 1.3),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Zeigt den Status von IR-Sender und IR-Empfänger sowie die Sendefrequenzen.
class _HardwareOverview extends StatelessWidget {
  final AsyncValue<IrHardwareInfo> hardwareAsync;
  final VoidCallback onRefresh;

  const _HardwareOverview({
    required this.hardwareAsync,
    required this.onRefresh,
  });

  static List<String> _carrierLabels(List<IrCarrierRange> ranges) {
    final labels = <String>[];
    for (final range in ranges) {
      final label = formatCarrierRange(range.minHz, range.maxHz);
      if (!labels.contains(label)) labels.add(label);
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Kein Außenpadding: Der Abstand zum Divider wird in der Über-Karte
    // einheitlich mit 12 dp gesetzt; innen 8 dp (Kopf→Inhalt), 12 dp vor
    // Frequenzen und Button.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const _BlockHeader(icon: Icons.sensors, title: 'IR-Hardware'),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 38),
          child: hardwareAsync.when(
            loading: () => Row(
              children: <Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Text(
                  'Wird geprüft …',
                  style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
            error: (error, stack) => Text(
              'IR-Hardware konnte nicht geprüft werden.',
              style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
            ),
            data: (info) {
              final carrierLabels = _carrierLabels(info.carrierRanges);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _StatusLine(label: 'IR-Blaster', present: info.hasIrEmitter),
                  const SizedBox(height: 6),
                  _StatusLine(label: 'IR-Empfänger', present: info.hasIrReceiver),
                  if (info.hasIrEmitter) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      'Sendefrequenzen',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (carrierLabels.isEmpty)
                      Text(
                        'Keine Angabe',
                        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final label in carrierLabels)
                            _FrequencyChip(label: label),
                        ],
                      ),
                  ],
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(left: 38),
          child: OutlinedButton.icon(
            onPressed: onRefresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Hardware erneut prüfen'),
          ),
        ),
      ],
    );
  }
}

class _StatusLine extends StatelessWidget {
  final String label;
  final bool present;

  const _StatusLine({required this.label, required this.present});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: <Widget>[
        Icon(
          present ? Icons.check_circle : Icons.cancel_outlined,
          size: 18,
          color: present ? scheme.primary : scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '$label ${present ? 'vorhanden' : 'nicht vorhanden'}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: present ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _FrequencyChip extends StatelessWidget {
  final String label;

  const _FrequencyChip({required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
        ),
      ),
    );
  }
}
