import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/models/remote_device.dart';
import '../utils/icon_catalog.dart';

/// Hintergrundfarbe der Themed Icons, wenn weder eine Gerätefarbe gesetzt
/// ist noch Dynamic Colors verwendet werden (kräftiges Blau).
const Color kThemedIconFallbackBackground = Color(0xFF1F88E6);

/// Form einer Themed-Icon-Kachel, angelehnt an die Launcher-Masken von
/// Android (Kreis, Squircle, abgerundetes Quadrat, Tropfen).
enum AppIconShape { circle, squircle, roundedSquare, teardrop }

/// Hintergrundfarbe einer Themed-Icon-Kachel.
///
/// Reihenfolge der Farbwahl:
/// 1. Eine gesetzte [deviceColor] gewinnt unverändert.
/// 2. Mit Dynamic Colors ([useDynamicColor]) wird der sanfte
///    Material-3-Ton `primaryContainer` der aktiven [scheme] verwendet.
/// 3. Sonst gilt die feste Fallback-Farbe
///    [kThemedIconFallbackBackground] (#1F88E6).
Color themedIconBackground({
  required ColorScheme scheme,
  Color? deviceColor,
  required bool useDynamicColor,
}) {
  if (deviceColor != null) return deviceColor;
  if (useDynamicColor) return scheme.primaryContainer;
  return kThemedIconFallbackBackground;
}

/// Vordergrundfarbe (Glyphe) zu einer Hintergrundfarbe, ohne
/// Theme-Abhängigkeit: reines Schwarz oder Weiß, je nachdem, welches
/// Kontrastverhältnis nach WCAG (relative Luminanz) höher ist. Der
/// Schwellenwert entspricht damit mindestens dem Verhältnis der beiden
/// Kandidaten; für Geometrie-Glyphen genügen 3:1, was so immer erreicht
/// wird.
Color themedIconForeground({required Color background}) {
  final luminance = background.computeLuminance();
  // Weiß hat die Luminanz 1,0, Schwarz 0,0 (WCAG: (L + 0,05) / …).
  final contrastWithWhite = (1.0 + 0.05) / (luminance + 0.05);
  final contrastWithBlack = (luminance + 0.05) / (0.0 + 0.05);
  return contrastWithWhite >= contrastWithBlack ? Colors.white : Colors.black;
}

/// Glyphe zu [iconKey] beziehungsweise zur Gerätekategorie [category]:
/// zuerst das Symbol zum Schlüssel, dann das Standard-Symbol der
/// Kategorie, sonst der Fallback [Icons.settings_remote].
///
/// Erkennung über `IconCatalog.iconFor`, weil `deviceIcon` unbekannte
/// Schlüssel sofort auf `settings_remote` abbildet und so nicht zwischen
/// „bekannt“ und „unbekannt“ unterschieden werden kann. Eigene Glyphen
/// (z. B. `kelvin_plus`) werden von den Aufrufern weiterhin über
/// `IconCatalog.iconWidget` gerendert; hier liefern sie ihren
/// Platzhalter aus dem Katalog.
IconData themedDeviceGlyph({String? iconKey, DeviceCategory? category}) {
  final glyphFromKey = IconCatalog.iconFor(iconKey);
  if (glyphFromKey != null) return glyphFromKey;
  final glyphFromCategory = IconCatalog.iconFor(category?.iconKey);
  if (glyphFromCategory != null) return glyphFromCategory;
  return Icons.settings_remote;
}

/// Pfad der Icon-Form [shape] in [rect].
///
/// - `circle`: das dem Rechteck einbeschriebene Oval.
/// - `squircle`: abgerundetes Rechteck mit Radius 30 % der kürzeren
///   Seite (kontinuierliche Annäherung über die Eckenbögen).
/// - `roundedSquare`: abgerundetes Rechteck mit Radius 20 % der
///   kürzeren Seite.
/// - `teardrop`: Tropfen mit Spitze oben rechts (konkrete Geometrie in
///   `_teardropPath`); Inhalt bleibt mittig platzierbar.
Path appIconShapePath(Rect rect, AppIconShape shape) {
  if (rect.isEmpty) return Path();
  switch (shape) {
    case AppIconShape.circle:
      return Path()..addOval(rect);
    case AppIconShape.squircle:
      return _roundedRectPath(rect, rect.shortestSide * 0.30);
    case AppIconShape.roundedSquare:
      return _roundedRectPath(rect, rect.shortestSide * 0.20);
    case AppIconShape.teardrop:
      return _teardropPath(rect);
  }
}

/// Abgerundetes Rechteck mit gegebenem [radius] (auf die halbe kürzere
/// Seite geklemmt).
Path _roundedRectPath(Rect rect, double radius) {
  final clamped = math.min(radius, rect.shortestSide / 2);
  return Path()
    ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(clamped)));
}

/// Tropfenform mit Spitze oben rechts, symmetrisch zur 45°-Diagonalen
/// (in einem quadratischen [rect]).
///
/// Konkrete Geometrie (Anteile an Breite `w` und Höhe `h` von [rect]):
/// - Körperkreismitte `C = (left + 0,42·w, top + 0,58h)`, Radius
///   `r = 0,42 · kürzere Seite`. Der Kreis berührt im Quadrat links
///   und unten die Kante und lässt oben/rechts Platz für die Spitze.
/// - Spitze `T = (left + 0,86·w, top + 0,14h)`. `C` und `T` liegen auf
///   der Anti-Diagonalen (`x + y` konstant im Quadrat), also ist die
///   Form exakt 45°-symmetrisch.
/// - Zwei quadratische Bézier-Kurven verbinden die Spitze: vom
///   obersten Kreispunkt `(C.x, C.y − r)` mit Steuerpunkt `(T.x, C.y − r)`
///   nach `T`, und von `T` mit Steuerpunkt `(C.x + r, T.y)` zum
///   rechtesten Kreispunkt `(C.x + r, C.y)`. Die Steuerpunkte liegen
///   waagerecht/senkrecht zu den Kreispunkten, sodass die Kurven an den
///   Kreispunkten tangential (waagerecht bzw. senkrecht) ansetzen und
///   an der Spitze eine annähernd 90°-Ecke bilden.
/// - Der Körper schließt als 270°-Kreisbogen vom rechtesten Punkt über
///   unten und links zurück zum obersten Punkt.
Path _teardropPath(Rect rect) {
  final center = Offset(
    rect.left + rect.width * 0.42,
    rect.top + rect.height * 0.58,
  );
  final radius = rect.shortestSide * 0.42;
  final tip = Offset(
    rect.left + rect.width * 0.86,
    rect.top + rect.height * 0.14,
  );
  final topPoint = Offset(center.dx, center.dy - radius);
  final rightPoint = Offset(center.dx + radius, center.dy);
  final circleRect = Rect.fromCenter(
    center: center,
    width: radius * 2,
    height: radius * 2,
  );
  return Path()
    ..moveTo(topPoint.dx, topPoint.dy)
    ..quadraticBezierTo(tip.dx, topPoint.dy, tip.dx, tip.dy)
    ..quadraticBezierTo(rightPoint.dx, tip.dy, rightPoint.dx, rightPoint.dy)
    ..arcTo(circleRect, 0, math.pi * 3 / 2, false)
    ..close();
}

/// Clipper, der eine Icon-Form ([shape]) aus [appIconShapePath]
/// zuschneidet.
class AppIconShapeClipper extends CustomClipper<Path> {
  final AppIconShape shape;

  const AppIconShapeClipper(this.shape);

  @override
  Path getClip(Size size) => appIconShapePath(Offset.zero & size, shape);

  @override
  bool shouldReclip(AppIconShapeClipper oldClipper) =>
      oldClipper.shape != shape;
}

/// Ermittelt die Launcher-Maskenform der Geräte-Glyphen.
///
/// Android bietet keine öffentliche API für die verwendete Maske; die
/// native Kanalseite (`de.whosaidtim.ultraremote/app_icon`,
/// Methode `getIconShape`) liefert einen der Werte `circle`,
/// `squircle`, `roundedSquare` oder `teardrop`. Bei Fehler, fehlendem
/// Plugin oder unbekanntem Wert gilt [AppIconShape.squircle] als
/// gewollter Fallback. Das Ergebnis wird gecacht, der Kanal also nur
/// einmal befragt.
///
/// Aufrufer, die die tatsächliche Maske nutzen wollen, laden die Form
/// vorab über [resolve] und übergeben sie an `ThemeIcon`; das Widget
/// selbst arbeitet bewusst synchron (siehe dort).
class AppIconShapeResolver {
  AppIconShapeResolver._();

  static const MethodChannel _channel =
      MethodChannel('de.whosaidtim.ultraremote/app_icon');

  static Future<AppIconShape>? _cached;

  /// Die gecachte Maskenform (einmaliger Kanalaufruf).
  static Future<AppIconShape> resolve() => _cached ??= _load();

  static Future<AppIconShape> _load() async {
    try {
      final value = await _channel.invokeMethod<String>('getIconShape');
      switch (value) {
        case 'circle':
          return AppIconShape.circle;
        case 'roundedSquare':
          return AppIconShape.roundedSquare;
        case 'teardrop':
          return AppIconShape.teardrop;
        case 'squircle':
        default:
          return AppIconShape.squircle;
      }
    } on MissingPluginException {
      return AppIconShape.squircle;
    } on PlatformException {
      return AppIconShape.squircle;
    } on TypeError {
      return AppIconShape.squircle;
    }
  }
}

/// Eine gerätebezogene Glyphe ([iconKey] bzw. [category]) auf farbigem,
/// geformtem Grund – das „Themed Icon“.
///
/// Aufbau: quadratische Kachel der Größe [size], über [AppIconShapeClipper]
/// auf [shape] zugeschnitten, mit Hintergrund aus
/// [themedIconBackground] ([deviceColor], sonst bei [useDynamicColor]
/// das `primaryContainer` des aktuellen Themes, sonst
/// [kThemedIconFallbackBackground]). Die Glyphe sitzt zentriert bei
/// `size · 0,55` (Safe-Zone ≤ ~66 % der Kachel) in der kontrastierenden
/// Vordergrundfarbe aus [themedIconForeground]; eigene Glyphen wie
/// `kelvin_plus` rendern über `IconCatalog.iconWidget`.
///
/// Die Form wird synchron bestimmt: ohne explizites [shape] gilt
/// [AppIconShape.squircle]. Wer die echte Launcher-Maske braucht, lädt
/// sie vorab über `AppIconShapeResolver.resolve()` und übergibt das
/// Ergebnis hier – im Widget selbst wird bewusst kein asynchroner
/// Aufruf gestartet.
class ThemeIcon extends StatelessWidget {
  final String? iconKey;
  final DeviceCategory? category;
  final Color? deviceColor;
  final double size;
  final AppIconShape? shape;
  final bool useDynamicColor;

  const ThemeIcon({
    super.key,
    this.iconKey,
    this.category,
    this.deviceColor,
    this.size = 48,
    this.shape,
    this.useDynamicColor = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = themedIconBackground(
      scheme: scheme,
      deviceColor: deviceColor,
      useDynamicColor: useDynamicColor,
    );
    final foreground = themedIconForeground(background: background);
    final effectiveShape = shape ?? AppIconShape.squircle;
    final glyphSize = size * 0.55;
    final Widget glyph = IconCatalog.isCustomDrawnIcon(iconKey ?? '')
        ? IconCatalog.iconWidget(iconKey!, size: glyphSize, color: foreground)
        : Icon(
            themedDeviceGlyph(iconKey: iconKey, category: category),
            size: glyphSize,
            color: foreground,
          );
    return SizedBox(
      width: size,
      height: size,
      child: ClipPath(
        clipper: AppIconShapeClipper(effectiveShape),
        child: ColoredBox(
          color: background,
          child: Center(child: glyph),
        ),
      ),
    );
  }
}
