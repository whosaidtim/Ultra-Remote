import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';

/// Meldung für ein ungültiges HEX-Feld im Farb-Picker.
const String kColorPickerHexError =
    'Bitte 6 HEX-Zeichen eingeben (z. B. #FF8800)';

/// Öffnet einen Dialog zur Auswahl einer eigenen Farbe im RGB-Raum.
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

/// Dialog mit RGB-Slidern (je 0–255), HEX-Eingabe und Farb-Vorschau.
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
    _hexController.selection =
        TextSelection.collapsed(offset: _hexController.text.length);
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
  bool _applyHexFromField({required bool showError, bool normalizeText = false}) {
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
        SizedBox(
          width: 44,
          child: Text(
            '$value',
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = _currentColor;
    final previewTextColor =
        current.computeLuminance() > 0.5 ? Colors.black : Colors.white;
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
        FilledButton(
          onPressed: _submit,
          child: const Text('Farbe übernehmen'),
        ),
      ],
    );
  }
}
