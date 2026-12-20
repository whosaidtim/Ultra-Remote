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
  String _status = 'Wird heruntergeladen …';
  String? _errorMessage;
  bool _dismissed = false;
  bool _autoStartRequested = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _autoStartRequested) return;
      if (ref.read(catalogRepositoryProvider) != null || _dismissed) return;
      _autoStartRequested = true;
      unawaited(_startSetup());
    });
  }

  /// Lädt die Gerätedatenbank herunter, baut sie lokal auf und setzt das
  /// fertige Repository in [catalogRepositoryProvider]. Ein transienter
  /// Fehler beim allerersten Start (z. B. abgebrochener Download) wird
  /// einmal automatisch nach 2 Sekunden wiederholt; danach landen
  /// Fehler in [_errorMessage] (Anzeige mit „Erneut versuchen“/
  /// „Offline fortfahren“).
  Future<void> _startSetup() async {
    if (_running) return;
    _running = true;
    Object? lastError;
    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (mounted) {
          setState(() {
            _errorMessage = null;
            _status = 'Wird heruntergeladen …';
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
              setState(() => _status = stage);
            },
          );
          if (!mounted) return;
          ref.read(catalogRepositoryProvider.notifier).state = repository;
          return;
        } catch (error) {
          lastError = error;
          debugPrint('Erststart-Katalog Versuch ${attempt + 1} fehlgeschlagen: $error');
          if (attempt == 0) {
            if (mounted) setState(() => _status = 'Erneut versuchen …');
            await Future<void>.delayed(const Duration(seconds: 2));
            if (!mounted) return;
          }
        }
      }
      if (!mounted) return;
      setState(
        () => _errorMessage = lastError is CatalogUpdateException
            ? lastError.message
            : 'Die Gerätedatenbank konnte nicht eingerichtet werden. '
                  'Bitte die Internetverbindung prüfen und es erneut versuchen.',
      );
    } finally {
      _running = false;
    }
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
                  'Gerätedatenbank wird eingerichtet',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'Ultra Remote lädt die Geräte-Datenbank (Flipper-IRDB, '
                  'ca. 21 MB) aus dem Internet herunter und baut sie lokal '
                  'auf. Das dauert nur beim allerersten Start.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                if (errorMessage == null) ...<Widget>[
                  // Snackbar-artiger Statusbereich: Spinner + Fortschritt.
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
                  const SizedBox(height: 24),
                ] else ...<Widget>[
                  Text(
                    errorMessage,
                    style: TextStyle(color: scheme.error),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _running
                        ? null
                        : () {
                            Haptics.tap();
                            unawaited(_startSetup());
                          },
                    child: const Text('Erneut versuchen'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _running
                        ? null
                        : () {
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
