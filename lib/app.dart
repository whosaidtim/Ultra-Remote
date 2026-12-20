import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'backend/catalog/catalog_update_service.dart';
import 'frontend/providers/app_providers.dart';
import 'frontend/router/app_router.dart';
import 'frontend/theme/app_theme.dart';
import 'frontend/utils/haptics.dart';

/// Wurzel-Widget von Ultra Remote: Themes (Dynamic Colors + Fallback,
/// AMOLED-Dunkelmodus), deutsche Lokalisierung und Router.
class UltraRemoteApp extends ConsumerWidget {
  const UltraRemoteApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(effectiveSettingsProvider);
    final themeMode = ref.watch(themeModeProvider);
    Haptics.enabled = settings.hapticsEnabled;

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final useDynamic = settings.dynamicColorEnabled;
        final lightTheme = AppTheme.light(
          dynamicScheme: useDynamic ? lightDynamic : null,
          seedIndex: settings.seedColorIndex,
        );
        final darkTheme = AppTheme.dark(
          dynamicScheme: useDynamic ? darkDynamic : null,
          seedIndex: settings.seedColorIndex,
        );
        return MaterialApp.router(
          title: 'Ultra Remote',
          debugShowCheckedModeBanner: false,
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: themeMode,
          routerConfig: router,
          builder: (context, child) => _CatalogGate(child: child),
          locale: const Locale('de', 'DE'),
          supportedLocales: const <Locale>[Locale('de', 'DE'), Locale('de')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
        );
      },
    );
  }
}

/// Erststart-Gate um die App (`MaterialApp.router`): Solange noch keine
/// Gerätedatenbank eingerichtet ist, wird statt der App eine
/// Vollbild-Einrichtungsansicht gezeigt und die Datenbank einmalig
/// automatisch aus dem Internet heruntergeladen und lokal aufgebaut.
/// Sobald ein Katalog-Repository vorliegt oder der Nutzer „Offline
/// fortfahren“ getippt hat, läuft die App unverändert weiter (Finder und
/// TV-Killer zeigen dann ihre bestehenden Nicht-verfügbar-Zustände).
class _CatalogGate extends ConsumerStatefulWidget {
  final Widget? child;

  const _CatalogGate({required this.child});

  @override
  ConsumerState<_CatalogGate> createState() => _CatalogGateState();
}

class _CatalogGateState extends ConsumerState<_CatalogGate> {
  String _status = 'Bereit';
  String? _errorMessage;
  bool _dismissed = false;
  bool _started = false;
  bool _running = false;

  /// Sichtbares Fortschritts-Log (letzte Schritte, neueste unten),
  /// damit jederzeit erkennbar ist, was die Einrichtung gerade tut.
  final List<String> _logLines = <String>[];

  void _appendLog(String stage) {
    if (_logLines.isEmpty || _logLines.last != stage) {
      _logLines.add(stage);
      while (_logLines.length > 8) {
        _logLines.removeAt(0);
      }
    }
  }

  /// Lädt die Gerätedatenbank herunter, baut sie lokal auf und setzt das
  /// fertige Repository in [catalogRepositoryProvider]. Startet
  /// ausschließlich auf ausdrücklichen Fingertipp des Nutzers
  /// (kein Auto-Download); jeder Fortschrittsschritt landet im
  /// sichtbaren Log ([_logLines]), Fehler in [_errorMessage] mit
  /// „Erneut versuchen“/„Offline fortfahren“ zur Auswahl.
  Future<void> _startSetup() async {
    if (_running) return;
    _running = true;
    if (mounted) {
      setState(() {
        _started = true;
        _errorMessage = null;
        _status = 'Wird heruntergeladen …';
        _logLines
          ..clear()
          ..add('Starte Einrichtung …');
      });
    }
    try {
      final supportDirectory = await getApplicationSupportDirectory();
      if (!mounted) return;
      final repository = await CatalogUpdateService(
        supportDirectory,
      ).downloadAndInstall(
        onProgress: (stage) {
          if (!mounted) return;
          setState(() {
            _status = stage;
            _appendLog(stage);
          });
        },
      );
      if (!mounted) return;
      ref.read(catalogRepositoryProvider.notifier).state = repository;
    } on CatalogUpdateException catch (error) {
      debugPrint('Erststart-Katalog fehlgeschlagen: ${error.message}');
      if (!mounted) return;
      setState(() => _errorMessage = error.message);
    } catch (error) {
      debugPrint('Erststart-Katalog unerwartet fehlgeschlagen: $error');
      if (!mounted) return;
      setState(
        () => _errorMessage =
            'Die Gerätedatenbank konnte nicht eingerichtet werden. '
            'Bitte die Internetverbindung prüfen und es erneut versuchen.',
      );
    } finally {
      _running = false;
      if (mounted) setState(() {});
    }
  }

  /// Sichtbares Fortschritts-Log: die letzten Schritte der
  /// Einrichtung als kleine Zeilen (aktuelle Stufe separat oben).
  Widget _buildLogBox(ColorScheme scheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final line in _logLines)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                line,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repository = ref.watch(catalogRepositoryProvider);
    if (repository != null || _dismissed) {
      return widget.child ?? const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final errorMessage = _errorMessage;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.storage_outlined, size: 64, color: scheme.primary),
                const SizedBox(height: 24),
                Text(
                  _started
                      ? 'Gerätedatenbank wird eingerichtet'
                      : 'Gerätedatenbank einrichten',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  _started
                      ? 'Ultra Remote lädt die Geräte-Datenbank (Flipper-IRDB, '
                            'ca. 21 MB) aus dem Internet herunter und baut sie '
                            'lokal auf.'
                      : 'Für den Signal-Finder und die Datenbank wird die '
                            'Geräte-Datenbank (Flipper-IRDB, ca. 21 MB) '
                            'benötigt. Sie wird auf Wunsch heruntergeladen '
                            'und lokal aufgebaut – oder du fährst offline '
                            'fort.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                if (_running) ...<Widget>[
                  // Snackbar-artiger Statusbereich: Spinner + Fortschritt,
                  // darunter das sichtbare Schritt-Log.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.inverseSurface,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.onInverseSurface,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            _status,
                            style: TextStyle(color: scheme.onInverseSurface),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_logLines.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    _buildLogBox(scheme),
                  ],
                  const SizedBox(height: 24),
                ] else if (errorMessage != null) ...<Widget>[
                  Text(
                    errorMessage,
                    style: TextStyle(color: scheme.error),
                    textAlign: TextAlign.center,
                  ),
                  if (_logLines.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    _buildLogBox(scheme),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: () {
                      Haptics.tap();
                      unawaited(_startSetup());
                    },
                    child: const Text('Erneut versuchen'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      Haptics.tap();
                      setState(() => _dismissed = true);
                    },
                    child: const Text('Offline fortfahren'),
                  ),
                ] else ...<Widget>[
                  // Noch nichts gestartet: Download nur per Fingertipp,
                  // kein Auto-Download beim App-Start.
                  FilledButton(
                    onPressed: () {
                      Haptics.tap();
                      unawaited(_startSetup());
                    },
                    child: const Text('Gerätedatenbank herunterladen'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      Haptics.tap();
                      setState(() => _dismissed = true);
                    },
                    child: const Text('Offline fortfahren'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
