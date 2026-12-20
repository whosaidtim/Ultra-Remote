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
  /// als Alias für `'tri_up'` bestehen. Die Sektor-Formen sind Quadranten
  /// einer Scheibe: `'wedge_up'` (Nordost), `'wedge_right'` (Südost),
  /// `'wedge_down'` (Südwest) und `'wedge_left'` (Nordwest) – vier Kacheln
  /// im 2×2-Block ohne Abstand ergeben eine geschlossene Scheibe (Spitzen
  /// treffen sich in der gemeinsamen Mitte, Bögen schließen lückenlos an;
  /// die Ringvariante hinterlässt dabei das Mittelloch). `'wedge'` bleibt
  /// Alias für `'wedge_up'`. Unbekannte Werte fallen auf `'rounded'`
  /// zurück.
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
    // Formen (Dreieck-Spitze oben, Sektor-Spitze in der Quadranten-Ecke)
    // innerhalb der Silhouette bleibt: Nord-Quadranten nach oben,
    // Süd-Quadranten nach unten.
    final double compactDy = switch (shape) {
      'wedge' || 'wedge_up' || 'wedge_left' => -12,
      'wedge_right' || 'wedge_down' => 12,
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
                          // beim Sektor-Quadranten diagonal zur Mitte des
                          // Quadranten hin (je 10 % der Breite/Höhe:
                          // wedge_up rechts-hoch, wedge_right rechts-tief,
                          // wedge_down links-tief, wedge_left links-hoch;
                          // die Ringvariante hat zur Spitze hin ein Loch).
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
                              offset: Offset(
                                constraints.maxWidth * 0.10,
                                -constraints.maxHeight * 0.10,
                              ),
                              child: content,
                            ),
                            'wedge_right' => Transform.translate(
                              offset: Offset(
                                constraints.maxWidth * 0.10,
                                constraints.maxHeight * 0.10,
                              ),
                              child: content,
                            ),
                            'wedge_down' => Transform.translate(
                              offset: Offset(
                                -constraints.maxWidth * 0.10,
                                constraints.maxHeight * 0.10,
                              ),
                              child: content,
                            ),
                            'wedge_left' => Transform.translate(
                              offset: Offset(
                                -constraints.maxWidth * 0.10,
                                -constraints.maxHeight * 0.10,
                              ),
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
/// - `wedge_up` (Alias `wedge`), `wedge_right`, `wedge_down`,
///   `wedge_left`: Quadranten-Tortensektoren (Nordost, Südost, Südwest,
///   Nordwest) – vier Kacheln im 2×2-Block ohne Abstand bilden eine
///   geschlossene Scheibe, siehe [_irButtonWedgePath].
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
      // Nordost-Quadrant: Spitze in der unteren linken Ecke, Bogen von der
      // oberen linken zur unteren rechten Ecke (Nordost-Ecke bleibt leer).
      return _irButtonWedgePath(
        rect,
        apex: Offset(rect.left, rect.bottom),
        radiusX: rect.width,
        radiusY: rect.height,
        startAngle: -math.pi / 2,
      );
    case 'wedge_right':
      // Südost-Quadrant: Spitze in der oberen linken Ecke, Bogen von der
      // oberen rechten zur unteren linken Ecke.
      return _irButtonWedgePath(
        rect,
        apex: Offset(rect.left, rect.top),
        radiusX: rect.width,
        radiusY: rect.height,
        startAngle: 0,
      );
    case 'wedge_down':
      // Südwest-Quadrant: Spitze in der oberen rechten Ecke, Bogen von der
      // unteren rechten zur oberen linken Ecke.
      return _irButtonWedgePath(
        rect,
        apex: Offset(rect.right, rect.top),
        radiusX: rect.width,
        radiusY: rect.height,
        startAngle: math.pi / 2,
      );
    case 'wedge_left':
      // Nordwest-Quadrant: Spitze in der unteren rechten Ecke, Bogen von
      // der unteren linken zur oberen rechten Ecke.
      return _irButtonWedgePath(
        rect,
        apex: Offset(rect.right, rect.bottom),
        radiusX: rect.width,
        radiusY: rect.height,
        startAngle: math.pi,
      );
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

/// Quadranten-Tortensektor einer Scheibe für Ring-Steuerkreuze (Vorbild:
/// Logitech Z906): Spitze in einer Kachelecke (= Mittelpunkt der Ellipse),
/// zwei gerade Radialkanten entlang der beiden angrenzenden Kachelkanten,
/// außen ein elliptischer 90°-Bogen von Ecke zu Ecke. Die äußere Ecke der
/// Kachel bleibt außerhalb des Bogens leer (Scheibenform).
///
/// Vier Kacheln im 2×2-Block mit Abstand 0 ergeben die volle Scheibe: Die
/// Spitzen treffen sich in der gemeinsamen Blockmitte, die Radialkanten
/// liegen auf den gemeinsamen Kachelkauten (den Nahtlinien des Blocks) und
/// die Bögen stoßen an den Blockkanten-Mitten lückenlos aneinander.
///
/// Je Quadrant (Sweep immer +90°, Radien = volle Breite/Höhe,
/// `pointOn(w) = apex + (radiusX·cos(w), radiusY·sin(w))`, Winkel in
/// Flutter-Konvention: 0 = rechts, positiv im Uhrzeigersinn bei y nach
/// unten):
/// - `wedge_up` (Alias `wedge`) = Nordost: apex (left, bottom),
///   Start −90°: Bogen von (left, top) nach (right, bottom).
/// - `wedge_right` = Südost: apex (left, top), Start 0°:
///   von (right, top) nach (left, bottom).
/// - `wedge_down` = Südwest: apex (right, top), Start +90°:
///   von (right, bottom) nach (left, top).
/// - `wedge_left` = Nordwest: apex (right, bottom), Start 180°:
///   von (left, bottom) nach (right, top).
///
/// Voller Sektor: moveTo(apex) → lineTo(Bogenstart) → arcTo(Ellipse,
/// Startwinkel, +90°) → lineTo(apex) → close. Die Radialkanten sind Geraden.
///
/// Ist die Zelle groß genug (`shortestSide >= 80`), wird ein Ringsegment
/// gezeichnet: Band zwischen Außenbogen und Innenbogen (gleiche Ellipsen-
/// Mitte apex, Radien × 0,45) – Außen-Endpunkt → arcTo außen (+90°) →
/// lineTo Innen-Endpunkt → arcTo innen (−90°) → close. Im 2×2-Verbund
/// entsteht so das Mittelloch der Scheibe. Kleinere Zellen nutzen den
/// vollen Sektor, damit die Taste in dichten Rastern lesbar bleibt.
Path _irButtonWedgePath(
  Rect rect, {
  required Offset apex,
  required double radiusX,
  required double radiusY,
  required double startAngle,
}) {
  const double sweepAngle = math.pi / 2;

  Offset pointOn(double angle) {
    return Offset(
      apex.dx + radiusX * math.cos(angle),
      apex.dy + radiusY * math.sin(angle),
    );
  }

  final Rect ellipse = Rect.fromCenter(
    center: apex,
    width: radiusX * 2,
    height: radiusY * 2,
  );
  final Offset arcStart = pointOn(startAngle);

  if (rect.shortestSide < 80) {
    // Voller Sektor: gerade Radialkanten zur Spitze, echter Ellipsen-Bogen.
    return Path()
      ..moveTo(apex.dx, apex.dy)
      ..lineTo(arcStart.dx, arcStart.dy)
      ..arcTo(ellipse, startAngle, sweepAngle, false)
      ..lineTo(apex.dx, apex.dy)
      ..close();
  }

  // Ringsegment: Innenbogen auf derselben Ellipse/Mitte, Radien
  // × 0,32 – das Mittelloch hat damit Z906-Proportion (ca. ein
  // Drittel des Scheiben-Durchmessers) statt eines großen Lochs.
  const double innerScale = 0.32;
  final Rect innerEllipse = Rect.fromCenter(
    center: apex,
    width: radiusX * 2 * innerScale,
    height: radiusY * 2 * innerScale,
  );
  final double endAngle = startAngle + sweepAngle;
  final Offset innerEnd = Offset(
    apex.dx + radiusX * innerScale * math.cos(endAngle),
    apex.dy + radiusY * innerScale * math.sin(endAngle),
  );

  return Path()
    ..moveTo(arcStart.dx, arcStart.dy)
    ..arcTo(ellipse, startAngle, sweepAngle, false)
    ..lineTo(innerEnd.dx, innerEnd.dy)
    ..arcTo(innerEllipse, endAngle, -sweepAngle, false)
    ..close();
}
