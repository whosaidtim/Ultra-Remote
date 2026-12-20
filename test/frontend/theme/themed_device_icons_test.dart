import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ultra_remote/backend/models/remote_device.dart';
import 'package:ultra_remote/frontend/theme/app_theme.dart';
import 'package:ultra_remote/frontend/theme/themed_device_icons.dart';

/// WCAG-Kontrastverhältnis zwischen zwei Farben (relative Luminanz).
double _contrastRatio(Color a, Color b) {
  final luminanceA = a.computeLuminance();
  final luminanceB = b.computeLuminance();
  final lighter = math.max(luminanceA, luminanceB);
  final darker = math.min(luminanceA, luminanceB);
  return (lighter + 0.05) / (darker + 0.05);
}

ColorScheme _lightScheme() => ColorScheme.fromSeed(
      seedColor: const Color(0xFF1E88E5),
      brightness: Brightness.light,
    );

ColorScheme _darkScheme() => ColorScheme.fromSeed(
      seedColor: const Color(0xFF1E88E5),
      brightness: Brightness.dark,
    );

Widget _harness(ThemeData theme, Widget child) {
  return MaterialApp(
    theme: theme,
    home: Scaffold(body: Center(child: child)),
  );
}

/// Pumppt ein `ThemeIcon` (Dynamic Color an) im Theme zu [scheme] und
/// prüft Hintergrund, Vordergrund und die mittige Glyphe.
Future<void> _expectDynamicIcon(
  WidgetTester tester, {
  required ColorScheme scheme,
  required ThemeData theme,
}) async {
  await tester.pumpWidget(
    _harness(theme, const ThemeIcon(iconKey: 'tv')),
  );
  await tester.pump();

  expect(find.byIcon(Icons.tv), findsOneWidget);
  final background = scheme.primaryContainer;
  expect(
    find.byWidgetPredicate(
      (widget) => widget is ColoredBox && widget.color == background,
    ),
    findsOneWidget,
    reason: 'Hintergrund $background',
  );
  final icon = tester.widget<Icon>(find.byIcon(Icons.tv));
  expect(icon.color, themedIconForeground(background: background));

  final tileCenter = tester.getCenter(find.byType(ThemeIcon));
  final glyphCenter = tester.getCenter(find.byIcon(Icons.tv));
  expect(glyphCenter.dx, closeTo(tileCenter.dx, 1));
  expect(glyphCenter.dy, closeTo(tileCenter.dy, 1));
}

void main() {
  final lightScheme = _lightScheme();
  final darkScheme = _darkScheme();

  group('themedIconBackground', () {
    test('Fallback ist exakt #1F88E6 ohne Dynamic Color und Gerätefarbe',
        () {
      expect(kThemedIconFallbackBackground, const Color(0xFF1F88E6));
      expect(
        themedIconBackground(
          scheme: lightScheme,
          useDynamicColor: false,
        ),
        const Color(0xFF1F88E6),
      );
      expect(
        themedIconBackground(
          scheme: darkScheme,
          useDynamicColor: false,
        ),
        const Color(0xFF1F88E6),
      );
    });

    test('Mit Dynamic Color kommt primaryContainer des Schemas', () {
      expect(
        themedIconBackground(scheme: lightScheme, useDynamicColor: true),
        lightScheme.primaryContainer,
      );
      expect(
        themedIconBackground(scheme: darkScheme, useDynamicColor: true),
        darkScheme.primaryContainer,
      );
    });

    test('Gerätefarbe schlägt Dynamic Color und Fallback', () {
      const deviceColor = Color(0xFF43A047);
      expect(
        themedIconBackground(
          scheme: lightScheme,
          deviceColor: deviceColor,
          useDynamicColor: true,
        ),
        deviceColor,
      );
      expect(
        themedIconBackground(
          scheme: lightScheme,
          deviceColor: deviceColor,
          useDynamicColor: false,
        ),
        deviceColor,
      );
    });
  });

  group('themedIconForeground', () {
    test('wählt auf Weiß Schwarz und auf Schwarz Weiß', () {
      expect(
        themedIconForeground(background: Colors.white),
        Colors.black,
      );
      expect(
        themedIconForeground(background: Colors.black),
        Colors.white,
      );
    });

    test('erreicht mindestens 3:1 für alle Hintergrundfälle', () {
      final backgrounds = <Color>[
        kThemedIconFallbackBackground,
        Colors.white,
        Colors.black,
        lightScheme.primaryContainer,
        darkScheme.primaryContainer,
      ];
      for (final background in backgrounds) {
        final foreground = themedIconForeground(background: background);
        expect(
          _contrastRatio(foreground, background),
          greaterThanOrEqualTo(3.0),
          reason: 'Hintergrund $background mit Vordergrund $foreground',
        );
      }
    });
  });

  group('themedDeviceGlyph', () {
    test('bekannter Schlüssel liefert dessen IconData', () {
      expect(themedDeviceGlyph(iconKey: 'tv'), Icons.tv);
      expect(themedDeviceGlyph(iconKey: 'speaker'), Icons.speaker);
    });

    test('unbekannter Schlüssel fällt auf die Kategorie zurück', () {
      expect(
        themedDeviceGlyph(
          iconKey: 'gibt_es_nicht',
          category: DeviceCategory.tv,
        ),
        Icons.tv,
      );
      expect(
        themedDeviceGlyph(
          iconKey: 'gibt_es_nicht',
          category: DeviceCategory.soundbar,
        ),
        Icons.speaker,
      );
    });

    test('ohne Treffer gilt der Fallback Fernbedienung', () {
      expect(themedDeviceGlyph(), Icons.settings_remote);
      expect(
        themedDeviceGlyph(iconKey: 'gibt_es_nicht'),
        Icons.settings_remote,
      );
      expect(
        themedDeviceGlyph(iconKey: null, category: null),
        Icons.settings_remote,
      );
    });
  });

  group('appIconShapePath', () {
    const rect = Rect.fromLTWH(0, 0, 48, 48);

    test('alle Formen enthalten das Zentrum', () {
      for (final shape in AppIconShape.values) {
        final path = appIconShapePath(rect, shape);
        expect(
          path.contains(const Offset(24, 24)),
          isTrue,
          reason: 'Form $shape',
        );
      }
    });

    test('Kreis schließt die Ecken aus', () {
      final path = appIconShapePath(rect, AppIconShape.circle);
      expect(path.contains(const Offset(2, 2)), isFalse);
      expect(path.contains(const Offset(46, 2)), isFalse);
      expect(path.contains(const Offset(2, 46)), isFalse);
      expect(path.contains(const Offset(46, 46)), isFalse);
      expect(path.contains(const Offset(24, 2)), isTrue);
      expect(path.contains(const Offset(2, 24)), isTrue);
    });

    test('Squircle und abgerundetes Quadrat enthalten die Kantenmitten',
        () {
      for (final shape in <AppIconShape>[
        AppIconShape.squircle,
        AppIconShape.roundedSquare,
      ]) {
        final path = appIconShapePath(rect, shape);
        expect(path.contains(const Offset(24, 1)), isTrue, reason: '$shape');
        expect(path.contains(const Offset(24, 47)), isTrue, reason: '$shape');
        expect(path.contains(const Offset(1, 24)), isTrue, reason: '$shape');
        expect(path.contains(const Offset(47, 24)), isTrue, reason: '$shape');
        expect(path.contains(const Offset(2, 2)), isFalse, reason: '$shape');
      }
    });

    test('Tropfen enthält die Spitzenregion und schließt unten links aus',
        () {
      final path = appIconShapePath(rect, AppIconShape.teardrop);
      // Region entlang der 45°-Achse zur Spitze (0,86w / 0,14h).
      expect(path.contains(const Offset(38, 10)), isTrue);
      expect(path.contains(const Offset(40, 8)), isTrue);
      expect(path.contains(const Offset(2, 46)), isFalse);
      expect(path.contains(const Offset(2, 2)), isFalse);
    });

    test('Clipper liefert die Form und wechselt bei Formwechsel', () {
      const clipper = AppIconShapeClipper(AppIconShape.circle);
      final clipped = clipper.getClip(const Size(48, 48));
      expect(clipped.contains(const Offset(24, 24)), isTrue);
      expect(clipped.contains(const Offset(2, 2)), isFalse);
      expect(
        clipper.shouldReclip(const AppIconShapeClipper(AppIconShape.circle)),
        isFalse,
      );
      expect(
        clipper.shouldReclip(
          const AppIconShapeClipper(AppIconShape.teardrop),
        ),
        isTrue,
      );
    });
  });

  // Bewusst ein normaler `test()` statt `testWidgets()`: Der
  // Kanalaufruf wartet ohne Mock-Handler auf das fehlende Plugin und
  // würde sonst in der FakeAsync-Zone eines Widget-Tests nie fertig.
  test('Resolver fällt ohne Plugin auf Squircle zurück', () async {
    expect(
      await AppIconShapeResolver.resolve(),
      AppIconShape.squircle,
    );
  });

  group('ThemeIcon', () {
    testWidgets('Dynamic aus: Fallback-Hintergrund und mittige Glyphe',
        (tester) async {
      await tester.pumpWidget(
        _harness(
          AppTheme.light(dynamicScheme: lightScheme),
          const ThemeIcon(iconKey: 'tv', useDynamicColor: false),
        ),
      );
      await tester.pump();

      final iconFinder = find.byIcon(Icons.tv);
      expect(iconFinder, findsOneWidget);
      final icon = tester.widget<Icon>(iconFinder);
      expect(icon.size, 48 * 0.55);
      expect(icon.color, Colors.black);

      final tileCenter = tester.getCenter(find.byType(ThemeIcon));
      final glyphCenter = tester.getCenter(iconFinder);
      expect(glyphCenter.dx, closeTo(tileCenter.dx, 1));
      expect(glyphCenter.dy, closeTo(tileCenter.dy, 1));

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox &&
              widget.color == kThemedIconFallbackBackground,
        ),
        findsOneWidget,
      );
    });

    // Hell und dunkel in getrennten Tests: Beim Pump-Wechsel des Themes
    // auf denselben Widget-Baum würde die Theme-Animation von
    // `MaterialApp` die Zielfarben erst nach Ablauf zeigen.
    testWidgets('Dynamic an: primaryContainer im hellen Theme',
        (tester) async {
      await _expectDynamicIcon(
        tester,
        scheme: lightScheme,
        theme: AppTheme.light(dynamicScheme: lightScheme),
      );
    });

    testWidgets('Dynamic an: primaryContainer im dunklen Theme',
        (tester) async {
      await _expectDynamicIcon(
        tester,
        scheme: darkScheme,
        theme: AppTheme.dark(dynamicScheme: darkScheme),
      );
    });

    testWidgets('Gerätefarbe wird im Widget verwendet', (tester) async {
      const deviceColor = Color(0xFF43A047);
      await tester.pumpWidget(
        _harness(
          AppTheme.light(dynamicScheme: lightScheme),
          const ThemeIcon(iconKey: 'tv', deviceColor: deviceColor),
        ),
      );
      await tester.pump();

      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is ColoredBox && widget.color == deviceColor,
        ),
        findsOneWidget,
      );
    });

    testWidgets('eigene Glyphe kelvin_plus rendert den Text K+', (tester) async {
      await tester.pumpWidget(
        _harness(
          AppTheme.light(dynamicScheme: lightScheme),
          const ThemeIcon(iconKey: 'kelvin_plus', useDynamicColor: false),
        ),
      );
      await tester.pump();

      expect(find.text('K+'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
