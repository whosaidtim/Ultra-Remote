import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/icon_catalog.dart';

/// Animierte IR-Taste für das Tastenraster einer Fernbedienung.
///
/// Reagiert auf Berührung mit einer kurzen Skalierung und zeigt entweder
/// Symbol + Bezeichnung oder eine große Bezeichnung (z. B. Ziffern).
class IrButtonTile extends StatefulWidget {
  final String label;
  final String? iconKey;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Hervorgehobene Darstellung (z. B. für die Ein/Aus-Taste).
  final bool accent;

  /// Kompakte Darstellung: nur Symbol mit Tooltip (z. B. für das Fadenkreuz
  /// des Signal-Finders).
  final bool compact;

  /// `false` blendet die Taste aus (deaktiviert, z. B. wenn das Signal fehlt).
  final bool enabled;

  /// Ob die Bezeichnung sichtbar gezeigt wird. `false` zeigt nur das Symbol
  /// (kein Label-Text) – unabhängig von der Zellgröße; eine Taste ohne Symbol
  /// bleibt dann leer. Die Semantics-Bezeichnung bleibt davon unberührt und
  /// nennt immer den Label-Text (Barrierefreiheit). Standard `true` = wie
  /// bisher Symbol + Bezeichnung (kleine Zellen nur Symbol).
  final bool showLabel;

  /// Eigene Hintergrundfarbe als ARGB-Wert (z. B. aus dem WYSIWYG-Editor);
  /// `null` = Standardfarbe (bzw. Akzentfarbe für die Power-Taste). Eine
  /// gesetzte Farbe schlägt die Akzentdarstellung.
  final int? colorValue;

  /// Form der Taste als String-Schlüssel (Backend-API `buttonShape`):
  /// `'rounded'` (Standard), `'rect'`, `'pill'`, `'circle'`, `'semi'`,
  /// `'triangle'`, `'diamond'` oder `'wedge'`. Für Steuerkreuz-Segmente, die
  /// zur Mitte zeigen, gibt es zusätzlich die orientierten Dreiecke
  /// `'tri_up'` (Spitze oben), `'tri_down'` (Spitze unten), `'tri_left'`
  /// (Spitze links) und `'tri_right'` (Spitze rechts); `'triangle'` bleibt
  /// als Alias für `'tri_up'` bestehen. Die Sektor-Form gibt es analog in
  /// vier Orientierungen (`'wedge_up'` oben, `'wedge_down'` unten,
  /// `'wedge_left'` links, `'wedge_right'` rechts); `'wedge'` bleibt Alias
  /// für `'wedge_up'`. Unbekannte Werte fallen auf `'rounded'` zurück.
  final String buttonShape;

  const IrButtonTile({
    super.key,
    required this.label,
    required this.iconKey,
    required this.onTap,
    this.onLongPress,
    this.accent = false,
    this.compact = false,
    this.enabled = true,
    this.showLabel = true,
    this.colorValue,
    this.buttonShape = 'rounded',
  });

  @override
  State<IrButtonTile> createState() => _IrButtonTileState();
}

class _IrButtonTileState extends State<IrButtonTile> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = IconCatalog.keyIcon(widget.iconKey);
    // Eigene Farbe (ARGB) hat Vorrang vor der Akzentdarstellung. Ein Wert
    // ohne Alpha-Kanal (z. B. reines RGB) wird als deckend behandelt.
    final Color? customColor = widget.colorValue == null
        ? null
        : Color(
            (widget.colorValue! >> 24) & 0xFF == 0
                ? 0xFF000000 | (widget.colorValue! & 0x00FFFFFF)
                : widget.colorValue!,
          );
    final background =
        customColor ??
        (widget.accent ? scheme.errorContainer : scheme.surfaceContainerHigh);
    // Lesbare Vordergrundfarbe zur eigenen Farbe: helle Farbe (Luminanz über
    // der Schwelle) bekommt dunklen Text, dunkle Farbe hellen Text.
    final foreground = customColor == null
        ? (widget.accent ? scheme.onErrorContainer : scheme.onSurface)
        : customColor.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;
    final iconColor = customColor != null
        ? foreground
        : (widget.accent ? scheme.onErrorContainer : scheme.primary);
    final isShortLabel = widget.label.trim().length <= 2;

    // Form der Taste: Standardformen als eingebaute ShapeBorders (Material +
    // InkWell nutzen dieselbe Border für Hintergrund, Clip und Splash),
    // Sonderformen (Halbkreis, Dreieck, Raute, Sektor) über eine eigene
    // ShapeBorder mit Path-Silhouette – dadurch bleiben Splash, Tap-Ziele
    // und die Press-Skalierung wie bisher erhalten.
    final String shape = widget.buttonShape;
    final ShapeBorder shapeBorder = switch (shape) {
      'rect' => RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      'pill' => const StadiumBorder(),
      'circle' => const CircleBorder(),
      'semi' ||
      'triangle' ||
      'tri_up' ||
      'tri_down' ||
      'tri_left' ||
      'tri_right' ||
      'diamond' ||
      'wedge' ||
      'wedge_up' ||
      'wedge_down' ||
      'wedge_left' ||
      'wedge_right' => _IrButtonShapeBorder(shape),
      _ => RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(widget.compact ? 18 : 22),
      ),
    };
    // Vertikale Verschiebung des kompakten Symbols, damit es bei den spitzen
    // Formen (Dreieck-Spitze oben, Sektor-Spitze in der Mitte) innerhalb der
    // Silhouette bleibt.
    final double compactDy = switch (shape) {
      'wedge' || 'wedge_up' => -12,
      'triangle' || 'tri_up' => 6,
      _ => 0,
    };

    final tile = Semantics(
      button: true,
      enabled: widget.enabled,
      label: 'Taste ${widget.label}',
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: Material(
          color: widget.enabled
              ? background
              : customColor != null
              ? customColor.withValues(alpha: 0.45)
              : scheme.surfaceContainerLow,
          shape: shapeBorder,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: shapeBorder,
            onTapDown: widget.enabled ? (_) => _setPressed(true) : null,
            onTapUp: widget.enabled ? (_) => _setPressed(false) : null,
            onTapCancel: widget.enabled ? () => _setPressed(false) : null,
            onTap: widget.enabled ? widget.onTap : null,
            onLongPress: widget.enabled ? widget.onLongPress : null,
            splashColor: customColor != null
                ? foreground.withValues(alpha: 0.15)
                : widget.accent
                ? scheme.onErrorContainer.withValues(alpha: 0.12)
                : scheme.primary.withValues(alpha: 0.12),
            highlightColor: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Center(
                child: widget.compact && icon != null
                    ? Transform.translate(
                        offset: Offset(0, compactDy),
                        child: Icon(
                          icon,
                          size: 26,
                          color: widget.enabled
                              ? iconColor
                              : foreground.withValues(alpha: 0.35),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          // Kleine Zellen (z. B. viele Spalten im Raster):
                          // Symbol kleiner und nur Symbol statt Symbol +
                          // Bezeichnung, damit nichts überläuft.
                          final onlyIcon =
                              icon != null &&
                              widget.label.trim().isNotEmpty &&
                              (constraints.maxHeight < 42 ||
                                  constraints.maxWidth < 44);
                          final double iconSize =
                              constraints.maxHeight < 36 ||
                                  constraints.maxWidth < 36
                              ? 18
                              : constraints.maxHeight < 48 ||
                                    constraints.maxWidth < 48
                              ? 22
                              : 27;
                          final labelColor = widget.enabled
                              ? foreground
                              : foreground.withValues(alpha: 0.4);
                          final Widget content;
                          if (!widget.showLabel) {
                            // Bezeichnung ausgeblendet: nur das Symbol zeigen
                            // (unabhängig von der Zellgröße); ohne Symbol
                            // bleibt die Taste leer. Das Label steht weiterhin
                            // in der Semantics oben (Barrierefreiheit).
                            content = icon != null
                                ? Icon(
                                    icon,
                                    size: iconSize,
                                    color: widget.enabled
                                        ? iconColor
                                        : foreground.withValues(alpha: 0.35),
                                  )
                                : const SizedBox.shrink();
                          } else if (icon != null && onlyIcon) {
                            content = Icon(
                              icon,
                              size: iconSize,
                              color: widget.enabled
                                  ? iconColor
                                  : foreground.withValues(alpha: 0.35),
                            );
                          } else {
                            content = Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (icon != null) ...<Widget>[
                                  Icon(
                                    icon,
                                    size: iconSize,
                                    color: widget.enabled
                                        ? iconColor
                                        : foreground.withValues(alpha: 0.35),
                                  ),
                                  if (widget.label
                                      .trim()
                                      .isNotEmpty) ...<Widget>[
                                    SizedBox(
                                      height: constraints.maxHeight < 56
                                          ? 3
                                          : 5,
                                    ),
                                    Text(
                                      widget.label,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        height: 1.15,
                                        color: labelColor,
                                      ),
                                    ),
                                  ],
                                ] else
                                  Text(
                                    widget.label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: isShortLabel
                                          ? (constraints.maxHeight < 52
                                                ? 18
                                                : 24)
                                          : (constraints.maxHeight < 52
                                                ? 12
                                                : 14),
                                      fontWeight: FontWeight.w700,
                                      height: 1.15,
                                      color: labelColor,
                                    ),
                                  ),
                              ],
                            );
                          }
                          // Inhalt in den sicheren Innenbereich der Form
                          // rücken: bei den Dreieck-Segmenten zur Basis hin
                          // (tri_up/'triangle' nach unten, tri_down nach
                          // oben, tri_left nach rechts, tri_right nach
                          // links – jeweils zum Schwerpunkt der Fläche),
                          // beim Sektor leicht zur Segmentseite hin
                          // (wedge_up nach oben, wedge_down nach unten,
                          // wedge_left nach links, wedge_right nach
                          // rechts; die volle Sektorform füllt die Zelle,
                          // nur die Ringvariante hat in der Mitte ein Loch).
                          // Bei Raute,
                          // Halbkreis und Kreis nur die Breite begrenzen,
                          // damit nichts über die Silhouette hinausragt.
                          final Widget shiftedContent = switch (shape) {
                            'triangle' || 'tri_up' => Transform.translate(
                              offset: Offset(0, constraints.maxHeight * 0.10),
                              child: content,
                            ),
                            'tri_down' => Transform.translate(
                              offset: Offset(0, -constraints.maxHeight * 0.10),
                              child: content,
                            ),
                            'tri_left' => Transform.translate(
                              offset: Offset(constraints.maxWidth * 0.12, 0),
                              child: content,
                            ),
                            'tri_right' => Transform.translate(
                              offset: Offset(-constraints.maxWidth * 0.12, 0),
                              child: content,
                            ),
                            'wedge' || 'wedge_up' => Transform.translate(
                              offset: Offset(0, -constraints.maxHeight * 0.10),
                              child: content,
                            ),
                            'wedge_down' => Transform.translate(
                              offset: Offset(0, constraints.maxHeight * 0.10),
                              child: content,
                            ),
                            'wedge_right' => Transform.translate(
                              offset: Offset(constraints.maxWidth * 0.10, 0),
                              child: content,
                            ),
                            'wedge_left' => Transform.translate(
                              offset: Offset(-constraints.maxWidth * 0.10, 0),
                              child: content,
                            ),
                            _ => content,
                          };
                          final double? widthFactor = switch (shape) {
                            'triangle' ||
                            'tri_up' ||
                            'tri_down' ||
                            'wedge' ||
                            'wedge_up' ||
                            'wedge_down' ||
                            'wedge_left' ||
                            'wedge_right' => 0.62,
                            'tri_left' || 'tri_right' => 0.58,
                            'diamond' => 0.60,
                            'semi' => 0.84,
                            'circle' => 0.72,
                            _ => null,
                          };
                          if (widthFactor == null ||
                              !constraints.maxWidth.isFinite) {
                            return shiftedContent;
                          }
                          return SizedBox(
                            width: constraints.maxWidth * widthFactor,
                            child: shiftedContent,
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    final result = widget.compact
        ? Tooltip(message: widget.label, child: tile)
        : tile;
    // Einzelne Tasten beim Tippen/Scrollen isoliert neu zeichnen.
    return RepaintBoundary(child: result);
  }
}

/// ShapeBorder für die Sonderformen einer Taste (`semi`, die Dreieck-
/// Segmente `triangle`/`tri_up`/`tri_down`/`tri_left`/`tri_right`,
/// `diamond`, die Sektoren `wedge`/`wedge_up`/`wedge_down`/`wedge_left`/
/// `wedge_right`).
///
/// Die Border trägt keine Linienkontur (`BorderSide` gibt es hier nicht);
/// sie liefert nur die Silhouette als [Path]. `Material` füllt diese Fläche
/// mit der Hintergrundfarbe und clippt den Ink-Splash darauf, `InkWell`
/// bekommt dieselbe Border als `customBorder` – so funktionieren Hintergrund,
/// Splash und Tippen für alle Formen gleich. Die Pfade werden erst beim
/// Zeichnen aus dem jeweiligen Rechteck erzeugt (kein Clipper im Baum).
class _IrButtonShapeBorder extends ShapeBorder {
  const _IrButtonShapeBorder(this.shape);

  /// Form-Schlüssel: `'semi'`, `'triangle'`/`'tri_up'`/`'tri_down'`/
  /// `'tri_left'`/`'tri_right'`, `'diamond'` oder `'wedge'`/`'wedge_up'`/
  /// `'wedge_down'`/`'wedge_left'`/`'wedge_right'`.
  final String shape;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => this;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    return _irButtonShapePath(rect, shape);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) {
    // Ohne Borderstärke ist die Innenkante identisch zur Außenkante.
    return _irButtonShapePath(rect, shape);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    // Keine Kontur zeichnen – nur die Silhouette füllen (siehe oben).
  }

  @override
  bool operator ==(Object other) {
    return other is _IrButtonShapeBorder && other.shape == shape;
  }

  @override
  int get hashCode => shape.hashCode;
}

/// Silhouette einer Sonderform für das Rechteck [rect].
///
/// - `tri_up` (Alias `triangle`): Dreieck mit Spitze oben, Basis unten.
/// - `tri_down`: Dreieck mit Spitze unten, Basis oben.
/// - `tri_left`/`tri_right`: Dreiecke mit Spitze links/rechts, Basis an der
///   gegenüberliegenden Zellkante – als Segmente eines Steuerkreuzes, die
///   zur Mitte zeigen.
/// - `diamond`: Raute als Polygon über die Kantenmitten der Zelle
///   (oben-Mitte → rechts-Mitte → unten-Mitte → links-Mitte, keine Ecken
///   und keine Rundung); der Inhalt bleibt aufrecht und zentriert, nur der
///   Hintergrund wird zur Raute geclippt.
/// - `semi`: Halbkapsel/Halbkreis-Silhouette – die obere Hälfte ist eine
///   halbe Ellipse (Bogen über die volle Breite), die Seiten laufen bis zur
///   Grundlinie mit gerader Unterkante. So füllt die Taste ihre Zelle wie
///   die übrigen Formen und der Inhalt kann mittig sitzen.
/// - `wedge_up` (Alias `wedge`), `wedge_down`, `wedge_left`,
///   `wedge_right`: Tortensektoren mit Segmentfläche oben, unten, links
///   bzw. rechts, siehe [_irButtonWedgePath].
Path _irButtonShapePath(Rect rect, String shape) {
  final center = rect.center;
  switch (shape) {
    case 'triangle':
    case 'tri_up':
      // Spitze an der oberen Kantenmitte, Basis entlang der Unterkante.
      return Path()
        ..moveTo(center.dx, rect.top)
        ..lineTo(rect.right, rect.bottom)
        ..lineTo(rect.left, rect.bottom)
        ..close();
    case 'tri_down':
      // Spitze an der unteren Kantenmitte, Basis entlang der Oberkante.
      return Path()
        ..moveTo(center.dx, rect.bottom)
        ..lineTo(rect.left, rect.top)
        ..lineTo(rect.right, rect.top)
        ..close();
    case 'tri_left':
      // Spitze an der linken Kantenmitte, Basis entlang der rechten Kante.
      return Path()
        ..moveTo(rect.left, center.dy)
        ..lineTo(rect.right, rect.top)
        ..lineTo(rect.right, rect.bottom)
        ..close();
    case 'tri_right':
      // Spitze an der rechten Kantenmitte, Basis entlang der linken Kante.
      return Path()
        ..moveTo(rect.right, center.dy)
        ..lineTo(rect.left, rect.bottom)
        ..lineTo(rect.left, rect.top)
        ..close();
    case 'diamond':
      return Path()
        ..moveTo(center.dx, rect.top)
        ..lineTo(rect.right, center.dy)
        ..lineTo(center.dx, rect.bottom)
        ..lineTo(rect.left, center.dy)
        ..close();
    case 'wedge':
    case 'wedge_up':
      return _irButtonWedgePath(rect, quarterTurns: 0);
    case 'wedge_right':
      return _irButtonWedgePath(rect, quarterTurns: 1);
    case 'wedge_down':
      return _irButtonWedgePath(rect, quarterTurns: 2);
    case 'wedge_left':
      return _irButtonWedgePath(rect, quarterTurns: 3);
    case 'semi':
    default:
      // Halbe Ellipse oben (Bogen von π bis 2π über die Ellipse, die die
      // ganze Zelle umschreibt), gerade Kante unten.
      final ellipse = Rect.fromCenter(
        center: center,
        width: rect.width,
        height: rect.height,
      );
      return Path()
        ..moveTo(rect.left, rect.bottom)
        ..lineTo(rect.left, center.dy)
        ..arcTo(ellipse, math.pi, math.pi, false)
        ..lineTo(rect.right, rect.bottom)
        ..close();
  }
}

/// Voll-Sektor (Fächer) für Ring-Steuerkreuze, der die ganze Zelle ausnutzt
/// und zentriert liegt – keine halbe Ellipse mehr.
///
/// Lokale Geometrie für `wedge_up` (Segmentfläche oben, im kanonischen
/// Koordinatensystem mit Breite `across` und Höhe `along`):
/// - Spitze A in der Mitte der der Segmentrichtung gegenüberliegenden Kante
///   (unten): A = (across/2, along)
/// - obere Ecken TL = (0, 0) und TR = (across, 0) an der Segmentkante
/// - Seiten als quadratische Kurven A→TL und TR→A mit Kontrollpunkten an den
///   Seitenkanten auf 72 % der Höhe (`along − 0,28·along`): Die Seiten wölben
///   nach außen zu den unteren Ecken, die Bounding-Box ist die ganze Zelle.
/// - oberer Bogen TL→TR als quadratische Kurve mit Kontrolle bei
///   (across/2, 0,18·along), leicht nach innen gewölbt.
///
/// Pfad: A → Kurve → TL → Kurve → TR → Kurve → A → close.
///
/// Orientierungen entstehen durch Rotation dieser lokalen Geometrie um die
/// Rect-Mitte, parametrisiert über [quarterTurns] (¼-Umdrehungen im
/// Uhrzeigersinn bei y nach unten): `wedge_up` 0, `wedge_right` 1 (+90°),
/// `wedge_down` 2 (180°), `wedge_left` 3 (−90°). Die Achsenmaße werden
/// dabei mitrotiert (`across`/`along` tauschen bei ±90°), sodass die
/// Bounding-Box auch an nicht-quadratischen Zellen exakt das Rect bleibt.
///
/// Ist die Zelle groß genug (`shortestSide >= 80`), wird statt des Voll-
/// Sektors ein Ringsegment gezeichnet: ein Band zwischen der Außenform und
/// einer um Faktor 0,45 von der Spitze A aus skalierten Innenform – das
/// passt zu kreisförmigen Ringen wie dem der Logitech Z906. Kleinere Zellen
/// nutzen den vollen Sektor, damit die Taste in dichten Rastern lesbar
/// bleibt.
Path _irButtonWedgePath(Rect rect, {required int quarterTurns}) {
  final center = rect.center;
  // Achsenmaße im kanonischen System: Quer- und Längsrichtung tauschen bei
  // den ±90°-Orientierungen, damit die Form die Zelle exakt ausfüllt.
  final bool sideways = quarterTurns == 1 || quarterTurns == 3;
  final double across = sideways ? rect.height : rect.width;
  final double along = sideways ? rect.width : rect.height;

  // Punkt aus dem kanonischen System (Ursprung an der linken Segment-Ecke,
  // Spitze unten-mittig) in Rect-Koordinaten überführen: Relativposition zur
  // kanonischen Mitte um [quarterTurns] × 90° um die Rect-Mitte drehen.
  Offset mapPoint(Offset point) {
    final relX = point.dx - across / 2;
    final relY = point.dy - along / 2;
    final (rotX, rotY) = switch (quarterTurns) {
      1 => (-relY, relX), // +90° (Uhrzeigersinn, y nach unten)
      2 => (-relX, -relY), // 180°
      3 => (relY, -relX), // -90°
      _ => (relX, relY), // 0°
    };
    return Offset(center.dx + rotX, center.dy + rotY);
  }

  // Kanonische Punkte der wedge_up-Geometrie.
  final apex = Offset(across / 2, along);
  final topLeft = Offset.zero;
  final topRight = Offset(across, 0);
  final sideControlLeft = Offset(0, along - 0.28 * along);
  final sideControlRight = Offset(across, along - 0.28 * along);
  final topControl = Offset(across / 2, 0.18 * along);

  final apexRect = mapPoint(apex);
  final topLeftRect = mapPoint(topLeft);
  final topRightRect = mapPoint(topRight);
  final topControlRect = mapPoint(topControl);

  if (rect.shortestSide < 80) {
    // Voller Sektor: Spitze an der Gegenkante, gebogene Seiten zu den
    // Segment-Ecken, leicht eingewölbter oberer Bogen.
    return Path()
      ..moveTo(apexRect.dx, apexRect.dy)
      ..quadraticBezierTo(
        mapPoint(sideControlLeft).dx,
        mapPoint(sideControlLeft).dy,
        topLeftRect.dx,
        topLeftRect.dy,
      )
      ..quadraticBezierTo(
        topControlRect.dx,
        topControlRect.dy,
        topRightRect.dx,
        topRightRect.dy,
      )
      ..quadraticBezierTo(
        mapPoint(sideControlRight).dx,
        mapPoint(sideControlRight).dy,
        apexRect.dx,
        apexRect.dy,
      )
      ..close();
  }

  // Ringsegment: Innenform um Faktor 0,45 von der Spitze A aus skaliert.
  Offset scaleFromApex(Offset point) {
    return Offset(
      apex.dx + 0.45 * (point.dx - apex.dx),
      apex.dy + 0.45 * (point.dy - apex.dy),
    );
  }

  final topLeftInner = mapPoint(scaleFromApex(topLeft));
  final topRightInner = mapPoint(scaleFromApex(topRight));
  final topControlInner = mapPoint(scaleFromApex(topControl));

  return Path()
    ..moveTo(topLeftRect.dx, topLeftRect.dy)
    ..quadraticBezierTo(
      topControlRect.dx,
      topControlRect.dy,
      topRightRect.dx,
      topRightRect.dy,
    )
    ..lineTo(topRightInner.dx, topRightInner.dy)
    ..quadraticBezierTo(
      topControlInner.dx,
      topControlInner.dy,
      topLeftInner.dx,
      topLeftInner.dy,
    )
    ..close();
}
