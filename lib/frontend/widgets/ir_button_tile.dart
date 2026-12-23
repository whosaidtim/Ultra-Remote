import 'dart:math' as math;
import 'dart:ui' as ui;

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

  /// Farben eines Farbverlaufs auf der Taste (diagonal von oben-links
  /// nach unten-rechts). Ab 2 Farben aktiv: Bei Füllung füllt der
  /// Verlauf die ganze Silhouette, im Ringmodus (siehe [gradientRing])
  /// malt er nur einen Ring am Rand. Weniger als 2 Farben = wie bisher
  /// ohne Verlauf.
  final List<Color>? gradientColors;

  /// `true` = Farbverlauf nur als Ring am Rand (normale Füllung bleibt),
  /// `false` = Farbverlauf füllt die ganze Taste.
  final bool gradientRing;

  /// Form der Taste als String-Schlüssel (Backend-API `buttonShape`):
  /// `'rounded'` (Standard), `'rect'`, `'pill'`, `'circle'`, `'semi'`,
  /// `'triangle'`, `'diamond'` oder `'wedge'`. Für Steuerkreuz-Segmente, die
  /// zur Mitte zeigen, gibt es zusätzlich die orientierten Dreiecke
  /// `'tri_up'` (Spitze oben), `'tri_down'` (Spitze unten), `'tri_left'`
  /// (Spitze links) und `'tri_right'` (Spitze rechts); `'triangle'` bleibt
  /// als Alias für `'tri_up'` bestehen. Die Sektor-Formen sind Kardinal-
  /// Segmente einer Scheibe (Plus-Anordnung um eine leere Mittelzelle):
  /// `'wedge_up'` (oben), `'wedge_down'` (unten), `'wedge_right'` (rechts)
  /// und `'wedge_left'` (links) – Ausschnitte einer gemeinsamen Scheibe,
  /// deren Mittelpunkt in der leeren Mittelzelle liegt (die Ringvariante
  /// hinterlässt dabei das Mittelloch um den Scheibenmittelpunkt).
  /// `'wedge'` bleibt Alias für `'wedge_up'`. Unbekannte Werte fallen auf
  /// `'rounded'` zurück.
  final String buttonShape;

  /// Gemeinsame Silhouette aller Tasten der Anordnung (nur Light
  /// Mode, siehe [irButtonArrangementSilhouette]) samt der Position
  /// dieser Taste darin ([shadowMaskOrigin] = obere linke Ecke der
  /// Kachel in denselben Koordinaten). Der weiche Schatten wird damit
  /// auf den Außenbereich der Gesamtanordnung begrenzt: Er liegt nie
  /// auf einer Taste (auch nicht auf Nachbarn oder Nähten), sondern
  /// nur nach außen auf dem Hintergrund; [shadowMaskHolesPath]
  /// (Löcher der Anordnung, z. B. Mittelloch eines Rings) wird
  /// zusätzlich herausgelöscht, damit auch dort kein Schatten
  /// landet. `null` = unbegrenzter Schatten nur dieser Taste
  /// (z. B. Drag-Vorschau, Test-Tasten im Finder).
  final Path? shadowMaskPath;
  final Path? shadowMaskHolesPath;
  final Offset? shadowMaskOrigin;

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
    this.gradientColors,
    this.gradientRing = false,
    this.buttonShape = 'rounded',
    this.shadowMaskPath,
    this.shadowMaskHolesPath,
    this.shadowMaskOrigin,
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
    // Farbverlauf: erst ab 2 Farben aktiv. Ausgeblendete Tasten
    // bekommen einen abgeblassten Verlauf (wie die Hintergrundfarbe).
    final List<Color> gradientPaintColors =
        (widget.gradientColors?.length ?? 0) >= 2
        ? widget.gradientColors!
              .map(
                (color) => widget.enabled
                    ? color
                    : color.withValues(alpha: color.a * 0.45),
              )
              .toList()
        : const <Color>[];
    final bool hasGradient = gradientPaintColors.length >= 2;
    final bool gradientFill = hasGradient && !widget.gradientRing;
    // Tatsächliche Symbolfarbe (ausgeblendete Tasten blasser) und
    // Render-Helfer: eigene Glyphen (Sonne +/−, K+/K−) werden als
    // Widget gezeichnet, alle übrigen Symbole wie bisher als `Icon`.
    final resolvedIconColor = widget.enabled
        ? iconColor
        : foreground.withValues(alpha: 0.35);
    Widget iconAt(double size) =>
        IconCatalog.isCustomDrawnIcon(widget.iconKey ?? '')
        ? IconCatalog.iconWidget(
            widget.iconKey!,
            size: size,
            color: resolvedIconColor,
          )
        : Icon(icon!, size: size, color: resolvedIconColor);
    final isShortLabel = widget.label.trim().length <= 2;
    // Einheitlicher, sehr dezenter Schatten für ALLE Tasten im
    // Light Mode (schwarz 16 %, Blur 11, Versatz (0,3) – siehe
    // `_TileSoftShadowPainter` unten), damit auch helle Eigenfarben
    // sauber vom Hintergrund abheben. Im Dark Mode bleibt alles
    // unverändert ohne Schatten.
    final bool isLightMode = scheme.brightness == Brightness.light;

    // Form der Taste: Standardformen als eingebaute ShapeBorders (Material +
    // InkWell nutzen dieselbe Border für Hintergrund, Clip und Splash),
    // Sonderformen (Halbkreis, Dreieck, Raute, Sektor) über eine eigene
    // ShapeBorder mit Path-Silhouette – dadurch bleiben Splash, Tap-Ziele
    // und die Press-Skalierung wie bisher erhalten.
    final String shape = widget.buttonShape;
    final ShapeBorder shapeBorder = irButtonTileShapeBorder(
      shape,
      compact: widget.compact,
    );
    // Vertikale Verschiebung des kompakten Symbols, damit es beim Dreieck
    // mit Spitze oben innerhalb der Silhouette bleibt. Alle übrigen Formen
    // (auch die Sektor-Segmente) zeigen ihr Symbol mittig.
    final double compactDy = switch (shape) {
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
          // Füllender Farbverlauf malt die Silhouette selbst (siehe
          // `_IrButtonGradientPainter` unten), die Material-Füllung
          // bleibt dann transparent.
          color: gradientFill
              ? Colors.transparent
              : widget.enabled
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
            // Unterste Schicht im InkWell: der Farbverlauf auf der
            // Form-Silhouette (nur wenn gesetzt), darüber der Inhalt.
            child: Stack(
              children: <Widget>[
                if (hasGradient)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _IrButtonGradientPainter(
                        shapeBorder,
                        colors: gradientPaintColors,
                        ring: widget.gradientRing,
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Center(
                    child: widget.compact && icon != null
                        ? Transform.translate(
                            offset: Offset(0, compactDy),
                            child: iconAt(26),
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
                                    ? iconAt(iconSize)
                                    : const SizedBox.shrink();
                              } else if (icon != null && onlyIcon) {
                                content = iconAt(iconSize);
                              } else {
                                content = Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    if (icon != null) ...<Widget>[
                                      iconAt(iconSize),
                                      if (widget.label
                                          .trim()
                                          .isNotEmpty) ...<Widget>[
                                        SizedBox(
                                          height: constraints.maxHeight < 56
                                              ? 3
                                              : 5,
                                        ),
                                        // Einzeilig mit Schrumpfen statt
                                        // Umbruch mitten im Wort (z. B.
                                        // „Wärme“/„r“ auf schmalen Kacheln).
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            widget.label,
                                            maxLines: 1,
                                            softWrap: false,
                                            overflow: TextOverflow.clip,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              height: 1.15,
                                              color: labelColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ] else
                                      // Wie oben: einzeilig schrumpfen statt
                                      // mitten im Wort umbrechen.
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          widget.label,
                                          maxLines: 1,
                                          softWrap: false,
                                          overflow: TextOverflow.clip,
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
                                      ),
                                  ],
                                );
                              }
                              // Inhalt in den sicheren Innenbereich der Form
                              // rücken: bei den Dreieck-Segmenten zur Basis hin
                              // (tri_up/'triangle' nach unten, tri_down nach
                              // oben, tri_left nach rechts, tri_right nach
                              // links – jeweils zum Schwerpunkt der Fläche).
                              // Die Sektor-Segmente (wedge*) werden um
                              // 10 % zur Segmentseite (nach außen) versetzt,
                              // sodass der Inhalt in der Mitte des Donut-
                              // Bandes sitzt und nicht in der Kachelmitte.
                              // Bei Raute, Halbkreis und Kreis nur die
                              // Breite begrenzen, damit nichts über die
                              // Silhouette hinausragt.
                              final Widget shiftedContent = switch (shape) {
                                'triangle' || 'tri_up' => Transform.translate(
                                  offset: Offset(
                                    0,
                                    constraints.maxHeight * 0.10,
                                  ),
                                  child: content,
                                ),
                                'tri_down' => Transform.translate(
                                  offset: Offset(
                                    0,
                                    -constraints.maxHeight * 0.10,
                                  ),
                                  child: content,
                                ),
                                'tri_left' => Transform.translate(
                                  offset: Offset(
                                    constraints.maxWidth * 0.12,
                                    0,
                                  ),
                                  child: content,
                                ),
                                'tri_right' => Transform.translate(
                                  offset: Offset(
                                    -constraints.maxWidth * 0.12,
                                    0,
                                  ),
                                  child: content,
                                ),
                                'wedge' || 'wedge_up' => Transform.translate(
                                  offset: Offset(
                                    0,
                                    -constraints.maxHeight * 0.10,
                                  ),
                                  child: content,
                                ),
                                'wedge_down' => Transform.translate(
                                  offset: Offset(
                                    0,
                                    constraints.maxHeight * 0.10,
                                  ),
                                  child: content,
                                ),
                                'wedge_right' => Transform.translate(
                                  offset: Offset(
                                    constraints.maxWidth * 0.10,
                                    0,
                                  ),
                                  child: content,
                                ),
                                'wedge_left' => Transform.translate(
                                  offset: Offset(
                                    -constraints.maxWidth * 0.10,
                                    0,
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
              ],
            ),
          ),
        ),
      ),
    );
    final result = widget.compact
        ? Tooltip(message: widget.label, child: tile)
        : tile;
    // Einzelne Tasten beim Tippen/Scrollen isoliert neu zeichnen.
    // Im Light Mode liegt darunter ein weicher, formfolgender
    // Schatten (siehe `_TileSoftShadowPainter`) – außerhalb der
    // RepaintBoundary der Kachel, damit er über die Kachelgrenzen
    // hinaus auf den Hintergrund fallen kann.
    if (!isLightMode) {
      return RepaintBoundary(child: result);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        // Schatten mit 20 dp Freiraum um die Kachel, damit der
        // Blur an runden Tasten und Sektoren nicht abgeschnitten
        // wird (der Pfad wird im Painter um den Freiraum versetzt).
        Positioned(
          left: -20,
          top: -20,
          right: -20,
          bottom: -20,
          child: CustomPaint(
            painter: _TileSoftShadowPainter(
              shapeBorder,
              inset: 20,
              maskPath: widget.shadowMaskPath,
              maskHolesPath: widget.shadowMaskHolesPath,
              maskOrigin: widget.shadowMaskOrigin,
            ),
          ),
        ),
        RepaintBoundary(child: result),
      ],
    );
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

/// Farbverlauf auf der Silhouette der Taste (diagonal von oben-links
/// nach unten-rechts). Im Füllmodus wird die Silhouette komplett mit
/// dem Verlauf gefüllt; im Ringmodus wird nur die Silhouette als
/// gestrichener Pfad (Breite 6, auf das Innere geclippt, sodass ein
/// 3 dp breiter Innenring sichtbar bleibt) mit dem Verlauf gemalt.
class _IrButtonGradientPainter extends CustomPainter {
  const _IrButtonGradientPainter(
    this.border, {
    required this.colors,
    required this.ring,
  });

  /// Form, deren Silhouette den Verlauf trägt.
  final ShapeBorder border;

  /// Verlauf-Farben (mindestens 2).
  final List<Color> colors;

  /// `true` = nur Ring am Rand, `false` = volle Füllung.
  final bool ring;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || colors.length < 2) return;
    final rect = Offset.zero & size;
    final path = border.getOuterPath(rect);
    final shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    ).createShader(rect);
    if (!ring) {
      canvas.drawPath(path, Paint()..shader = shader);
    } else {
      canvas.save();
      canvas.clipPath(path);
      canvas.drawPath(
        path,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_IrButtonGradientPainter oldDelegate) {
    if (oldDelegate.border != border || oldDelegate.ring != ring) {
      return true;
    }
    if (oldDelegate.colors.length != colors.length) return true;
    for (var i = 0; i < colors.length; i++) {
      if (oldDelegate.colors[i] != colors[i]) return true;
    }
    return false;
  }
}

/// Weicher, formfolgender Schatten unter der Taste (nur Light Mode):
/// die Silhouette der Form wird mit 16 % Schwarz, Blur ≈ 11 und
/// Versatz (0, 3) als Schatten gezeichnet, damit alle Tasten –
/// auch sehr helle Eigenfarben – klar und einheitlich vom
/// Hintergrund abheben. Bewusst wird die Silhouette zweimal
/// explizit geblurrt gefüllt statt `drawShadow` zu nutzen: Dessen
/// Schattenberechnung ist engineabhängig und hat bei den
/// zusammengesetzten, konkaven Sektor-Pfaden (`wedge*`, per
/// `Path.combine` mit dem Kachel-Rechteck geschnitten) auf
/// Geräten versetzte, abgesetzte Schattenbilder erzeugt (z. B.
/// am Segment rechts neben dem Mittelkreis). Die geblurrte
/// Füllung folgt exakt der Form und ist überall gleich.
/// [inset] ist der Freiraum der Zeichenfläche um die Kachel
/// (siehe Aufrufer).
///
/// Mit gesetzter [maskPath] (Silhouette der gesamten
/// Tastenanordnung) wird der Schatten auf den Außenbereich
/// begrenzt: Innerhalb der Maske wird er herausgelöscht, sodass
/// er nie auf einer Taste liegt (weder auf dieser noch auf
/// Nachbarn oder Nähten zwischen Segmenten), sondern nur nach
/// außen fällt; [maskHolesPath] löscht ihn zusätzlich in den
/// Löchern der Anordnung (z. B. Mittelloch eines Rings).
class _TileSoftShadowPainter extends CustomPainter {
  const _TileSoftShadowPainter(
    this.border, {
    required this.inset,
    this.maskPath,
    this.maskHolesPath,
    this.maskOrigin,
  });

  final ShapeBorder border;

  /// Freiraum der Zeichenfläche um die Kachel herum (in dp).
  final double inset;

  /// Silhouette der Anordnung in Anordnungs-Koordinaten
  /// (`null` = keine Begrenzung, Schatten nur dieser Taste).
  final Path? maskPath;

  /// Löcher der Anordnung (z. B. Mittelloch eines Rings) in
  /// denselben Koordinaten; wird zusammen mit [maskPath]
  /// herausgelöscht.
  final Path? maskHolesPath;

  /// Obere linke Ecke dieser Kachel in denselben Koordinaten wie
  /// [maskPath]; nur zusammen mit ihr gesetzt wirksam.
  final Offset? maskOrigin;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Rect.fromLTWH(
      inset,
      inset,
      size.width - inset * 2,
      size.height - inset * 2,
    );
    if (rect.isEmpty) return;
    // Eigene Ebene, damit die Maske per `clear` nur den Schatten
    // dieser Kachel beschneidet und nichts darunter Befindliches
    // (Hintergrund, früher gezeichnete Nachbarn) angreift.
    canvas.saveLayer(Rect.fromLTWH(0, 0, size.width, size.height), Paint());
    canvas.save();
    canvas.translate(0, 3);
    // Zweimal dieselbe geblurrte Füllung übereinander: Die
    // Einzel-Füllung erreicht an der Formkante nur die halbe
    // Deckkraft (Blur-Abfall nach innen), zweimal gestapelt
    // ergibt an der Kante wieder ≈ 16 % Schwarz – wie ein
    // klassischer Elevation-Schatten (Umbra an der Kante,
    // weicher Abfall nach außen). Der Innenbereich liegt unter
    // der deckenden Kachel und bleibt unsichtbar.
    final shadowPaint = Paint()
      ..color = const Color(0x29000000)
      ..imageFilter = ui.ImageFilter.blur(sigmaX: 5.5, sigmaY: 5.5);
    final silhouette = border.getOuterPath(rect);
    canvas.drawPath(silhouette, shadowPaint);
    canvas.drawPath(silhouette, shadowPaint);
    canvas.restore();
    final mask = maskPath;
    final origin = maskOrigin;
    if (mask != null && origin != null) {
      canvas.save();
      // Maske in die hiesigen Zeichen-Koordinaten schieben: Die
      // Kachel beginnt bei (inset, inset), in der Maske bei
      // [origin].
      canvas.translate(inset - origin.dx, inset - origin.dy);
      final clearPaint = Paint()..blendMode = BlendMode.clear;
      canvas.drawPath(mask, clearPaint);
      final holes = maskHolesPath;
      if (holes != null) canvas.drawPath(holes, clearPaint);
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TileSoftShadowPainter oldDelegate) =>
      oldDelegate.border != border ||
      oldDelegate.inset != inset ||
      oldDelegate.maskOrigin != maskOrigin ||
      !identical(oldDelegate.maskPath, maskPath) ||
      !identical(oldDelegate.maskHolesPath, maskHolesPath);
}

/// ShapeBorder einer Taste für ihren Form-Schlüssel (siehe
/// [IrButtonTile.buttonShape]). Wird auch von der Schatten-Maske
/// ([irButtonArrangementSilhouette]) genutzt, damit Silhouette
/// und Kachel exakt übereinstimmen.
ShapeBorder irButtonTileShapeBorder(String shape, {required bool compact}) {
  return switch (shape) {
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
      borderRadius: BorderRadius.circular(compact ? 18 : 22),
    ),
  };
}

/// Silhouette einer Tastenanordnung für die Schatten-Maske,
/// zweigeteilt in die exakte Vereinigung aller Tasten-Formen
/// (`silhouette`, Kanten exakt auf den Tasten) und die Löcher der
/// Anordnung (`holes`, z. B. das Mittelloch eines Steuerkreuz-
/// Rings oder eine von Tasten umschlossene Lücke). Jede Taste
/// begrenzt mit beiden Pfaden ihren Schatten auf den Außenbereich
/// der Anordnung – Schatten liegen nie auf Tasten oder in
/// Löchern, sondern nur nach außen auf dem Hintergrund.
///
/// [shapes] sind Rechteck + Form je Taste in gemeinsamen
/// Koordinaten (z. B. Inhaltspixeln der Remote-Ansicht).
({Path silhouette, Path holes}) irButtonArrangementSilhouette(
  List<({Rect rect, ShapeBorder border})> shapes,
) {
  Path? exact;
  Path? dilated;
  for (final shape in shapes) {
    final path = shape.border.getOuterPath(shape.rect);
    exact = exact == null
        ? path
        : Path.combine(PathOperation.union, exact, path);
    // Leicht aufgeblähte Form (Rechteck * 0,5 dp) nur für die
    // Loch-Erkennung: Nahezu berührende Segmente (z. B. eines
    // Steuerkreuz-Rings) verbinden sich dann in der Vereinigung
    // zu einer geschlossenen Kontur, sodass das Mittelloch als
    // echte Lochkontur entsteht – in der exakten Vereinigung
    // blieben die Segmente sonst u. U. um Bruchteile getrennt
    // und das Loch wäre gar keine Kontur.
    final grown = shape.border.getOuterPath(shape.rect.inflate(0.5));
    dilated = dilated == null
        ? grown
        : Path.combine(PathOperation.union, dilated, grown);
  }

  // Lochkonturen der aufgeblähten Vereinigung einsammeln. Loch vs.
  // Außenkontur wird NICHT über die Umlaufrichtung bestimmt (die
  // ist je nach Form/Engine uneinheitlich), sondern über die
  // Verschachtelungstiefe: Ein Punkt auf einer Lochkontur liegt
  // in genau einer sie umschließenden Außenkontur (Tiefe
  // ungerade); ein Punkt auf einer Außenkontur liegt in keiner
  // oder in einer geraden Zahl weiterer Konturen (z. B. Kreis im
  // Mittelloch: Tiefe 2). Die gefüllte Loch-Fläche liegt ~0,5 dp
  // innerhalb der echten Lochkante – ein für den weichen
  // Schatten-Auslauf unerheblicher Saum.
  final holes = Path();
  final grown = dilated;
  if (grown != null) {
    final contours = <Path>[];
    final probes = <Offset>[];
    for (final metric in grown.computeMetrics()) {
      contours.add(metric.extractPath(0, metric.length));
      Offset? probe;
      for (final fraction in const [0.5, 0.25, 0.75, 0.125]) {
        probe = metric.getTangentForOffset(metric.length * fraction)?.position;
        if (probe != null) break;
      }
      probes.add(probe ?? Offset.zero);
    }
    for (var i = 0; i < contours.length; i++) {
      var depth = 0;
      for (var j = 0; j < contours.length; j++) {
        if (j != i && contours[j].contains(probes[i])) depth++;
      }
      if (depth.isOdd) holes.addPath(contours[i], Offset.zero);
    }
  }
  return (silhouette: exact ?? Path(), holes: holes);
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
///   `wedge_left`: Kardinal-Segmente (Ausschnitte) einer gemeinsamen
///   Scheibe für die Plus-Anordnung um eine leere Mittelzelle – der
///   Scheibenmittelpunkt liegt außerhalb der Kachel, der Sektor wird mit
///   dem Rect geschnitten, siehe [_irButtonWedgePath].
Path _irButtonShapePath(Rect rect, String shape) {
  final center = rect.center;
  // Ringsegment-Variante der Sektoren ab dieser Zellengröße (Annulus).
  final bool wedgeRing = rect.shortestSide >= 80;
  // Zellmaß für die Scheiben-Segmente: Die Scheibe skaliert mit der
  // kürzeren Kachelseite (1 Zelle), nicht mit der ganzen Kachel.
  // So kann ein Segment z. B. volle Breite (3 Zellen) bei 1 Zelle
  // Höhe ziehen und überlappt die Diagonalecken – erst dann
  // schließen die vier Segmente zur vollständigen Donut-Scheibe
  // (Außenradius 1,5 Zellen, Mittelpunkt eine halbe Zelle hinter
  // der Innenkante).
  final double wedgeCell = rect.shortestSide;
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
      // Oberes Segment (Level): Scheibenmitte eine halbe Zelle unterhalb
      // der Unterkante (Mitte der leeren Zelle darunter).
      return _irButtonWedgePath(
        rect,
        center: Offset(center.dx, rect.bottom + wedgeCell * 0.5),
        radiusX: wedgeCell * 1.5,
        radiusY: wedgeCell * 1.5,
        startAngle: -3 * math.pi / 4,
        ring: wedgeRing,
      );
    case 'wedge_down':
      // Unteres Segment (Effect): Scheibenmitte eine halbe Zelle über der
      // Oberkante (Mitte der leeren Zelle darüber).
      return _irButtonWedgePath(
        rect,
        center: Offset(center.dx, rect.top - wedgeCell * 0.5),
        radiusX: wedgeCell * 1.5,
        radiusY: wedgeCell * 1.5,
        startAngle: math.pi / 4,
        ring: wedgeRing,
      );
    case 'wedge_right':
      // Rechtes Segment (Lauter): Scheibenmitte eine halbe Zelle links
      // der linken Kante (Mitte der leeren Zelle links).
      return _irButtonWedgePath(
        rect,
        center: Offset(rect.left - wedgeCell * 0.5, center.dy),
        radiusX: wedgeCell * 1.5,
        radiusY: wedgeCell * 1.5,
        startAngle: -math.pi / 4,
        ring: wedgeRing,
      );
    case 'wedge_left':
      // Linkes Segment (Leiser): Scheibenmitte eine halbe Zelle rechts
      // der rechten Kante (Mitte der leeren Zelle rechts).
      return _irButtonWedgePath(
        rect,
        center: Offset(rect.right + wedgeCell * 0.5, center.dy),
        radiusX: wedgeCell * 1.5,
        radiusY: wedgeCell * 1.5,
        startAngle: 3 * math.pi / 4,
        ring: wedgeRing,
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

/// Kardinal-Segment (Annulus-Ausschnitt) einer Scheibe für die Plus-
/// Anordnung einer Z906-Fernbedienung (Level oben, Effect unten, Leiser
/// links, Lauter rechts; Mitte bleibt eine leere Zelle).
///
/// Der Scheiben-Mittelpunkt [center] liegt **außerhalb** der Kachel, eine
/// halbe Kachel über die Innenkante hinaus (bei Abstand 0 die Mitte der
/// leeren Mittelzelle). Die Außen-Ellipse um [center] hat Radien
/// (1,5·width, 1,5·height); der 90°-Bogen berührt die Außenkante der
/// Kachel in ihrer Mitte, die beiden Radialstrahlen laufen exakt durch die
/// inneren Kachelecken (die Ecken zur Mittelzelle hin). Der Sektor wird
/// danach per `Path.combine(intersect, …)` mit dem Kachel-Rect geschnitten
/// – übrig bleibt der Scheiben-Ausschnitt innerhalb der Kachel (Bogen an
/// der Außenkante, Seiten an den Kachel-Rändern, Radialkanten zu den
/// inneren Ecken).
///
/// Je Orientierung (Sweep immer +90°,
/// `pointOn(w, scale) = center + (radiusX·scale·cos(w),
/// radiusY·scale·sin(w))`, Winkel in Flutter-Konvention: 0 = rechts,
/// positiv im Uhrzeigersinn bei y nach unten):
/// - `wedge_up` (Alias `wedge`): center (cx, bottom + 0,5·h),
///   Start −135° (Bogen −135°…−45° berührt die Oberkanten-Mitte,
///   Radialkanten durch die beiden unteren Ecken).
/// - `wedge_down`: center (cx, top − 0,5·h), Start +45°.
/// - `wedge_right`: center (left − 0,5·w, cy), Start −45°.
/// - `wedge_left`: center (right + 0,5·w, cy), Start +135°.
///
/// Voller Sektor: moveTo(center) → lineTo(Bogenstart) → arcTo(Ellipse,
/// Startwinkel, +90°) → lineTo(center) → close.
///
/// Ringvariante (`ring`, ab `shortestSide >= 80` im Aufrufer): Annulus-
/// Sektor zwischen Außen-Ellipse und Innen-Ellipse um denselben
/// Mittelpunkt [center] mit Radien × 0,4733 (also 0,71 Kachelmaße –
/// knapp über der halben Diagonalen der Mittelzelle 0,7071, sodass
/// der Innenbogen deren Ecken überdeckt und das Mittelloch rund
/// wird, Durchmesser ≈ 47 % der Scheibe) – Außenstart → arcTo außen
/// (+90°) → lineTo Innen-Endpunkt → arcTo innen (−90°) → close,
/// danach ebenfalls mit dem Rect geschnitten.
Path _irButtonWedgePath(
  Rect rect, {
  required Offset center,
  required double radiusX,
  required double radiusY,
  required double startAngle,
  required bool ring,
}) {
  const double sweepAngle = math.pi / 2;

  Offset pointOn(double angle, double scale) {
    return Offset(
      center.dx + radiusX * scale * math.cos(angle),
      center.dy + radiusY * scale * math.sin(angle),
    );
  }

  final Rect ellipse = Rect.fromCenter(
    center: center,
    width: radiusX * 2,
    height: radiusY * 2,
  );
  final Offset arcStart = pointOn(startAngle, 1);

  final Path sector;
  if (!ring) {
    // Voller Sektor: gerade Radialkanten, echter Ellipsen-Bogen.
    sector = Path()
      ..moveTo(center.dx, center.dy)
      ..lineTo(arcStart.dx, arcStart.dy)
      ..arcTo(ellipse, startAngle, sweepAngle, false)
      ..lineTo(center.dx, center.dy)
      ..close();
  } else {
    // Annulus-Sektor: Innenbogen um denselben Mittelpunkt. Der
    // Innenradius liegt mit 0,4733 × 1,5 = 0,71 Kachelmaßen knapp
    // über der halben Diagonalen der Mittelzelle (0,7071), sodass
    // der Innenbogen deren Ecken überdeckt und das Mittelloch rund
    // wird (Durchmesser ≈ 47 % der Scheibe).
    const double innerScale = 0.4733;
    final Rect innerEllipse = Rect.fromCenter(
      center: center,
      width: radiusX * 2 * innerScale,
      height: radiusY * 2 * innerScale,
    );
    final double endAngle = startAngle + sweepAngle;
    final Offset innerEnd = pointOn(endAngle, innerScale);

    sector = Path()
      ..moveTo(arcStart.dx, arcStart.dy)
      ..arcTo(ellipse, startAngle, sweepAngle, false)
      ..lineTo(innerEnd.dx, innerEnd.dy)
      ..arcTo(innerEllipse, endAngle, -sweepAngle, false)
      ..close();
  }

  // Scheiben-Ausschnitt innerhalb der Kachel: Sektor mit dem Rect schneiden
  // (der Mittelpunkt liegt außerhalb). Defensiv auf den ungeschnittenen
  // Pfad zurückfallen, falls der Schnitt leer ausfallen sollte.
  final Path clipped = Path.combine(
    PathOperation.intersect,
    sector,
    Path()..addRect(rect),
  );
  return clipped.getBounds().isEmpty ? sector : clipped;
}
