import 'package:material_ui/material_ui.dart';

import '../../backend/models/gradient_spec.dart';
import '../utils/haptics.dart';
import 'color_picker.dart';

/// Öffnet einen Dialog zur Auswahl eines Farbverlaufs für eine Taste
/// (Vorschau, Stil Füllung/Ring, 2–4 eigene Farben).
///
/// [initial] ist der vorbelegte Verlauf; ohne Wert startet der Dialog
/// mit dem Regenbogen-Verlauf. Rückgabe: der gewählte Verlauf,
/// `const GradientSpec.empty()` über „Verlauf entfernen“ (wenn ein
/// Verlauf vorbelegt war), oder `null` bei Abbruch.
Future<GradientSpec?> showGradientPickerDialog(
  BuildContext context, {
  GradientSpec? initial,
}) {
  return showDialog<GradientSpec>(
    context: context,
    builder: (context) => _GradientPickerDialog(initial: initial),
  );
}

/// Dialog mit Vorschau-Kasten, Stil-Auswahl (Füllung/Ring) und
/// Farb-Punkten, die einzeln über den Farb-Picker geändert werden.
class _GradientPickerDialog extends StatefulWidget {
  /// Vorbelegter Verlauf oder `null` (dann Regenbogen als Start).
  final GradientSpec? initial;

  const _GradientPickerDialog({this.initial});

  @override
  State<_GradientPickerDialog> createState() => _GradientPickerDialogState();
}

class _GradientPickerDialogState extends State<_GradientPickerDialog> {
  late List<int> _colors;
  late GradientStyle _style;
  int _selectedIndex = 0;

  /// Ob ein Verlauf vorbelegt war („Verlauf entfernen“ anzeigen).
  bool get _hasInitial => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null && !initial.isEmpty) {
      _colors = List<int>.from(initial.colors);
      _style = initial.style;
    } else {
      final rainbow = rainbowSpec();
      _colors = List<int>.from(rainbow.colors);
      _style = rainbow.style;
    }
  }

  List<Color> get _colorObjects =>
      _colors.map((value) => Color(value)).toList();

  /// Öffnet den Farb-Picker für den Punkt [index] und ersetzt dessen
  /// Farbe; der Punkt wird vorher als ausgewählt markiert.
  Future<void> _editColor(int index) async {
    if (index < 0 || index >= _colors.length) return;
    setState(() => _selectedIndex = index);
    Haptics.tap();
    final picked = await showColorPickerDialog(
      context,
      initialColor: Color(_colors[index]),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _colors[index] = picked.toARGB32();
      _selectedIndex = index;
    });
  }

  /// Fügt eine aufgehellte Variante der letzten Farbe hinzu.
  void _addColor() {
    if (_colors.length >= 4) return;
    Haptics.tap();
    final last = Color(_colors.last);
    final lightened = Color.lerp(last, Colors.white, 0.35) ?? last;
    setState(() {
      _colors.add(
        lightened == last
            ? Theme.of(context).colorScheme.primary.toARGB32()
            : lightened.toARGB32(),
      );
      _selectedIndex = _colors.length - 1;
    });
  }

  /// Entfernt die markierte Farbe (nur wenn mehr als 2 vorhanden).
  void _removeColor() {
    if (_colors.length <= 2) return;
    Haptics.tap();
    setState(() {
      _colors.removeAt(_selectedIndex);
      if (_selectedIndex >= _colors.length) {
        _selectedIndex = _colors.length - 1;
      }
    });
  }

  /// Setzt die Regenbogen-Farben (Stil bleibt erhalten).
  void _applyRainbow() {
    Haptics.tap();
    setState(() {
      _colors = List<int>.from(rainbowSpec(style: _style).colors);
      _selectedIndex = 0;
    });
  }

  void _submit() {
    Haptics.tap();
    Navigator.of(context)
        .pop(GradientSpec(colors: List<int>.from(_colors), style: _style));
  }

  /// Vorschau-Kasten: bei Füllung der komplette diagonale Verlauf, bei
  /// Ring eine neutrale Fläche mit Verlauf-Ring (Sweep-Verlauf auf
  /// einem Kreis mit herausgeschnittener Mitte).
  Widget _buildPreview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = _colorObjects;
    if (_style == GradientStyle.fill) {
      return Semantics(
        label: 'Vorschau: Verlauf füllt die Taste',
        child: Container(
          height: 76,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: colors,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
        ),
      );
    }
    return Semantics(
      label: 'Vorschau: Verlauf als Ring am Rand',
      child: Container(
        height: 76,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            // Erster Farbton am Ende schließt den Sweep ohne Sprung.
            gradient: SweepGradient(colors: <Color>[...colors, colors.first]),
          ),
          child: Container(
            margin: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.surface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildColorDots(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: <Widget>[
        for (var i = 0; i < _colors.length; i++)
          Semantics(
            button: true,
            label: 'Farbe ${i + 1} ändern',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _editColor(i),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Color(_colors[i]),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i == _selectedIndex
                        ? scheme.primary
                        : scheme.outlineVariant,
                    width: i == _selectedIndex ? 3 : 1.5,
                  ),
                ),
                child: i == _selectedIndex
                    ? Icon(
                        Icons.check,
                        size: 20,
                        color: Color(_colors[i]).computeLuminance() > 0.5
                            ? Colors.black
                            : Colors.white,
                      )
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = TextStyle(
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    );
    return AlertDialog(
      title: const Text('Farbverlauf'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _buildPreview(context),
              const SizedBox(height: 18),
              Text('Stil', style: labelStyle),
              const SizedBox(height: 8),
              SegmentedButton<GradientStyle>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<GradientStyle>>[
                  ButtonSegment<GradientStyle>(
                    value: GradientStyle.fill,
                    label: Text('Füllung'),
                  ),
                  ButtonSegment<GradientStyle>(
                    value: GradientStyle.ring,
                    label: Text('Ring'),
                  ),
                ],
                selected: <GradientStyle>{_style},
                onSelectionChanged: (selection) {
                  Haptics.tap();
                  setState(() => _style = selection.first);
                },
              ),
              const SizedBox(height: 18),
              Text('Farben', style: labelStyle),
              const SizedBox(height: 8),
              _buildColorDots(context),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  if (_colors.length < 4)
                    OutlinedButton.icon(
                      onPressed: _addColor,
                      icon: const Icon(Icons.add),
                      label: const Text('Farbe hinzufügen'),
                    ),
                  if (_colors.length > 2)
                    OutlinedButton.icon(
                      onPressed: _removeColor,
                      icon: const Icon(Icons.remove),
                      label: const Text('Entfernen'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _applyRainbow,
                    icon: const Icon(Icons.palette_outlined),
                    label: const Text('Regenbogen'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        if (_hasInitial)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: scheme.error),
            onPressed: () {
              Haptics.tap();
              Navigator.of(context).pop(const GradientSpec.empty());
            },
            child: const Text('Verlauf entfernen'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Übernehmen')),
      ],
    );
  }
}
