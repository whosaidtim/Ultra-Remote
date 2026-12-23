import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';

/// Meldung für ein ungültiges HEX-Feld im Farb-Picker.
const String kColorPickerHexError =
    'Bitte 6 HEX-Zeichen eingeben (z. B. #FF8800)';

/// Öffnet einen Dialog zur Auswahl einer eigenen Farbe (Farbfeld,
/// Farbton- und RGB-Slider, HEX-Eingabe, Live-Vorschau).
///
/// [initialColor] ist die vorbefüllte Farbe; ohne Wert wird die
/// Primärfarbe des Themes als Start verwendet. Der Rückgabewert ist
/// die gewählte Farbe mit voller Deckkraft oder `null` bei Abbruch.
Future<Color?> showColorPickerDialog(
  BuildContext context, {
  Color? initialColor,
}) {
  final resolved = initialColor ?? Theme.of(context).colorScheme.primary;
  return showDialog<Color>(
    context: context,
    builder: (context) => ColorPickerDialog(initialColor: resolved),
  );
}

/// Dialog mit Farbfeld (Sättigung × Helligkeit, wischbar),
/// Farbton-Slider, RGB-Slidern (je 0–255), HEX-Eingabe und
/// Live-Farb-Vorschau. Alle Regler halten sich gegenseitig
/// synchron (gemeinsamer RGB-Zustand unten).
class ColorPickerDialog extends StatefulWidget {
  /// Vorbefüllte Farbe oder `null` (dann greift die Theme-Primärfarbe).
  final Color? initialColor;

  const ColorPickerDialog({super.key, this.initialColor});

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  late final TextEditingController _hexController;
  late final FocusNode _hexFocusNode;

  int _red = 0;
  int _green = 0;
  int _blue = 0;
  String? _hexError;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController();
    _hexFocusNode = FocusNode();
    _hexFocusNode.addListener(_handleHexFocusChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final initial =
        widget.initialColor ?? Theme.of(context).colorScheme.primary;
    _setRgbFromColor(initial);
    _hexController.text = _formattedHex;
  }

  @override
  void dispose() {
    _hexFocusNode.removeListener(_handleHexFocusChange);
    _hexController.dispose();
    _hexFocusNode.dispose();
    super.dispose();
  }

  Color get _currentColor => Color.fromARGB(255, _red, _green, _blue);

  String get _formattedHex =>
      '#${_toHex(_red)}${_toHex(_green)}${_toHex(_blue)}';

  static String _toHex(int value) =>
      value.toRadixString(16).padLeft(2, '0').toUpperCase();

  static int _channel(double value) {
    final scaled = (value * 255).round();
    if (scaled < 0) return 0;
    if (scaled > 255) return 255;
    return scaled;
  }

  void _setRgbFromColor(Color color) {
    _red = _channel(color.r);
    _green = _channel(color.g);
    _blue = _channel(color.b);
  }

  /// RGB → HSV (Hue 0–360, Saturation/Value 0–1) für Farbfeld und
  /// Farbton-Slider.
  static ({double h, double s, double v}) _hsvFromRgb(int r, int g, int b) {
    final rn = r / 255;
    final gn = g / 255;
    final bn = b / 255;
    final maxC = math.max(rn, math.max(gn, bn));
    final minC = math.min(rn, math.min(gn, bn));
    final delta = maxC - minC;
    double hue = 0;
    if (delta > 0) {
      if (maxC == rn) {
        hue = 60 * (((gn - bn) / delta) % 6);
      } else if (maxC == gn) {
        hue = 60 * (((bn - rn) / delta) + 2);
      } else {
        hue = 60 * (((rn - gn) / delta) + 4);
      }
    }
    if (hue < 0) hue += 360;
    return (h: hue, s: maxC == 0 ? 0 : delta / maxC, v: maxC);
  }

  static (int, int, int) _rgbFromHsv(double h, double s, double v) {
    final hue = h % 360;
    final c = v * s;
    final x = c * (1 - (((hue / 60) % 2) - 1).abs());
    final m = v - c;
    final (double rn, double gn, double bn) = switch (hue) {
      < 60 => (c, x, 0.0),
      < 120 => (x, c, 0.0),
      < 180 => (0.0, c, x),
      < 240 => (0.0, x, c),
      < 300 => (x, 0.0, c),
      _ => (c, 0.0, x),
    };
    int channel(double value) =>
        ((value + m) * 255).round().clamp(0, 255).toInt();
    return (channel(rn), channel(gn), channel(bn));
  }

  static Color _colorFromHsv(double h, double s, double v) {
    final (r, g, b) = _rgbFromHsv(h, s, v);
    return Color.fromARGB(255, r, g, b);
  }

  /// Setzt die Farbe aus HSV-Werten (Farbfeld/Farbton) und hält
  /// HEX-Feld + Vorschau synchron.
  void _setColorFromHsv(double h, double s, double v) {
    final (r, g, b) = _rgbFromHsv(h, s, v);
    setState(() {
      _red = r;
      _green = g;
      _blue = b;
      _hexError = null;
    });
    _syncHexTextFromRgb();
  }

  void _onHueChanged(double hue) {
    final hsv = _hsvFromRgb(_red, _green, _blue);
    _setColorFromHsv(hue, hsv.s, hsv.v);
  }

  /// Parst `#RRGGBB` oder `RRGGBB` (genau 6 HEX-Zeichen), sonst `null`.
  static Color? _tryParseHex(String input) {
    final normalized = input.trim().replaceFirst('#', '');
    if (normalized.length != 6) return null;
    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(normalized)) return null;
    final value = int.parse(normalized, radix: 16);
    return Color.fromARGB(
      255,
      (value >> 16) & 0xFF,
      (value >> 8) & 0xFF,
      value & 0xFF,
    );
  }

  void _handleHexFocusChange() {
    if (!mounted) return;
    if (!_hexFocusNode.hasFocus) {
      _applyHexFromField(showError: true, normalizeText: true);
    }
  }

  void _syncHexTextFromRgb() {
    _hexController.text = _formattedHex;
    _hexController.selection = TextSelection.collapsed(
      offset: _hexController.text.length,
    );
  }

  void _onChannelChanged(int channel, double value) {
    final rounded = value.round().clamp(0, 255).toInt();
    setState(() {
      if (channel == 0) {
        _red = rounded;
      } else if (channel == 1) {
        _green = rounded;
      } else {
        _blue = rounded;
      }
      _hexError = null;
    });
    _syncHexTextFromRgb();
  }

  void _onHexChanged(String text) {
    final parsed = _tryParseHex(text);
    if (parsed != null) {
      setState(() {
        _setRgbFromColor(parsed);
        _hexError = null;
      });
      return;
    }
    // Noch beim Tippen: erst ab 6 Zeichen (ohne „#“) live als Fehler
    // markieren; kürzere (noch unvollständige) Eingaben zeigen den
    // Fehler erst beim Verlassen des Feldes oder beim Übernehmen.
    final stripped = text.trim().replaceFirst('#', '');
    if (stripped.length >= 6 && _hexError == null) {
      setState(() => _hexError = kColorPickerHexError);
    }
  }

  /// Übernimmt den HEX-Wert in die RGB-Kanäle. Bei ungültigem Wert wird
  /// (optional) der Fehler gesetzt und nichts übernommen.
  bool _applyHexFromField({
    required bool showError,
    bool normalizeText = false,
  }) {
    final parsed = _tryParseHex(_hexController.text);
    if (parsed == null) {
      if (showError && _hexError == null) {
        setState(() => _hexError = kColorPickerHexError);
      }
      return false;
    }
    setState(() {
      _setRgbFromColor(parsed);
      _hexError = null;
    });
    if (normalizeText) {
      _syncHexTextFromRgb();
    }
    return true;
  }

  void _submit() {
    if (!_applyHexFromField(showError: true, normalizeText: true)) {
      return;
    }
    Haptics.tap();
    Navigator.of(context).pop(_currentColor);
  }

  /// Zweidimensionales Farbfeld (Sättigung × Helligkeit) für den
  /// aktuellen Farbton: Tippen/Wischen setzt die Farbe sofort,
  /// die große Vorschau oben folgt live.
  Widget _buildColorField(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hsv = _hsvFromRgb(_red, _green, _blue);
    final hueColor = _colorFromHsv(hsv.h, 1, 1);
    const fieldHeight = 200.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          'Farbfeld',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            void onPosition(Offset position) {
              final width = constraints.maxWidth;
              if (width <= 0) return;
              final saturation = (position.dx / width)
                  .clamp(0.0, 1.0)
                  .toDouble();
              final value = (1 - position.dy / fieldHeight)
                  .clamp(0.0, 1.0)
                  .toDouble();
              _setColorFromHsv(hsv.h, saturation, value);
            }

            return Semantics(
              label: 'Farbfeld: Sättigung und Helligkeit wischen',
              value: _formattedHex,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (details) => onPosition(details.localPosition),
                onPanDown: (details) => onPosition(details.localPosition),
                onPanUpdate: (details) => onPosition(details.localPosition),
                onPanEnd: (_) => Haptics.tap(),
                child: Container(
                  height: fieldHeight,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: CustomPaint(
                      painter: _ColorFieldPainter(
                        hueColor: hueColor,
                        saturation: hsv.s,
                        value: hsv.v,
                        currentColor: _currentColor,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  /// Farbton-Slider (Hue 0°–360°) mit Regenbogen-Track; Sättigung
  /// und Helligkeit bleiben dabei erhalten.
  Widget _buildHueSlider(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hue = _hsvFromRgb(_red, _green, _blue).h;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 78,
          child: Text(
            'Farbton',
            maxLines: 1,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context)
                .copyWith(trackShape: const _RainbowSliderTrack()),
            child: Slider(
              value: hue,
              min: 0,
              max: 360,
              divisions: 360,
              label: '${hue.round()}°',
              onChanged: _onHueChanged,
              onChangeEnd: (_) => Haptics.tap(),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChannelRow({
    required String label,
    required Color labelColor,
    required int value,
    required int channel,
  }) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 20,
          child: Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w700, color: labelColor),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            divisions: 255,
            label: '$value',
            onChanged: (newValue) => _onChannelChanged(channel, newValue),
            onChangeEnd: (_) => Haptics.tap(),
          ),
        ),
        SizedBox(width: 44, child: Text('$value', textAlign: TextAlign.right)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = _currentColor;
    final previewTextColor = current.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;
    return AlertDialog(
      title: const Text('Farbe wählen'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                label: 'Aktuelle Farbe $_formattedHex',
                child: Container(
                  height: 76,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: current,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Text(
                    _formattedHex,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                      color: previewTextColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              _buildColorField(context),
              const SizedBox(height: 10),
              _buildHueSlider(context),
              const SizedBox(height: 4),
              _buildChannelRow(
                label: 'R',
                labelColor: const Color(0xFFE53935),
                value: _red,
                channel: 0,
              ),
              _buildChannelRow(
                label: 'G',
                labelColor: const Color(0xFF43A047),
                value: _green,
                channel: 1,
              ),
              _buildChannelRow(
                label: 'B',
                labelColor: const Color(0xFF1E88E5),
                value: _blue,
                channel: 2,
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _hexController,
                focusNode: _hexFocusNode,
                keyboardType: TextInputType.text,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'HEX-Farbe',
                  hintText: '#FF8800',
                  errorText: _hexError,
                ),
                onChanged: _onHexChanged,
                onSubmitted: (_) =>
                    _applyHexFromField(showError: true, normalizeText: true),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Farbe übernehmen')),
      ],
    );
  }
}

/// Zeichnet das Farbfeld: Sättigung (links Weiß → rechts reiner
/// Farbton) × Helligkeit (oben voll → unten Schwarz) plus eine
/// runde Markierung an der aktuellen Position.
class _ColorFieldPainter extends CustomPainter {
  const _ColorFieldPainter({
    required this.hueColor,
    required this.saturation,
    required this.value,
    required this.currentColor,
  });

  /// Reiner Farbton (Sättigung 1, Helligkeit 1) für den Verlauf.
  final Color hueColor;
  final double saturation;
  final double value;
  final Color currentColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(colors: <Color>[Colors.white, hueColor])
            .createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0x00000000), Colors.black],
        ).createShader(rect),
    );
    final center = Offset(saturation * size.width, (1 - value) * size.height);
    canvas.drawCircle(
      center,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = Colors.black.withValues(alpha: 0.45),
    );
    canvas.drawCircle(center, 10, Paint()..color = currentColor);
    canvas.drawCircle(
      center,
      10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_ColorFieldPainter oldDelegate) =>
      oldDelegate.hueColor != hueColor ||
      oldDelegate.saturation != saturation ||
      oldDelegate.value != value ||
      oldDelegate.currentColor != currentColor;
}

/// Regenbogen-Track für den Farbton-Slider (Hue 0°–360°).
class _RainbowSliderTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _RainbowSliderTrack();

  static const double _trackHeight = 14;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final overlayWidth = math.max(
      sliderTheme.thumbShape?.getPreferredSize(isEnabled, isDiscrete).width ??
          24,
      sliderTheme.overlayShape?.getPreferredSize(isEnabled, isDiscrete).width ??
          48,
    );
    final trackLeft = offset.dx + overlayWidth / 2;
    final trackRight = offset.dx + parentBox.size.width - overlayWidth / 2;
    final trackTop = offset.dy + (parentBox.size.height - _trackHeight) / 2;
    return Rect.fromLTRB(
      trackLeft,
      trackTop,
      trackRight,
      trackTop + _trackHeight,
    );
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final shader = const LinearGradient(
      colors: <Color>[
        Color(0xFFFF0000),
        Color(0xFFFFFF00),
        Color(0xFF00FF00),
        Color(0xFF00FFFF),
        Color(0xFF0000FF),
        Color(0xFFFF00FF),
        Color(0xFFFF0000),
      ],
    ).createShader(rect);
    context.canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(_trackHeight / 2)),
      Paint()..shader = shader,
    );
  }
}
