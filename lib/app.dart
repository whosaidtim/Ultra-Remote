import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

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
          locale: const Locale('de', 'DE'),
          supportedLocales: const <Locale>[Locale('de', 'DE'), Locale('de')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
        );
      },
    );
  }
}
