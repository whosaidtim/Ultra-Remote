import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../utils/haptics.dart';

/// Fragt eine Pause in Millisekunden ab (0–600000). Liefert `null` bei Abbruch.
Future<int?> showDelayDialog(
  BuildContext context, {
  required int initialMs,
  String title = 'Pause nach dem Befehl',
}) {
  return showDialog<int>(
    context: context,
    builder: (context) => _DelayDialog(initialMs: initialMs, title: title),
  );
}

class _DelayDialog extends StatefulWidget {
  final int initialMs;
  final String title;

  const _DelayDialog({required this.initialMs, required this.title});

  @override
  State<_DelayDialog> createState() => _DelayDialogState();
}

class _DelayDialogState extends State<_DelayDialog> {
  static const List<int> _presets = <int>[0, 250, 500, 1000, 1500, 2000, 3000, 5000];

  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initialMs}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_controller.text.trim());
    if (value == null || value < 0 || value > 600000) {
      setState(() => _error = 'Bitte gib eine Pause zwischen 0 und 600000 ms ein.');
      return;
    }
    Haptics.press();
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Pause in Millisekunden',
                  suffixText: 'ms',
                  errorText: _error,
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  for (final preset in _presets)
                    ActionChip(
                      label: Text(preset == 0 ? 'Keine' : _formatMs(preset)),
                      onPressed: () {
                        Haptics.tap();
                        setState(() {
                          _controller.text = '$preset';
                          _error = null;
                        });
                      },
                    ),
                ],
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
          child: const Text('Übernehmen'),
        ),
      ],
    );
  }

  static String _formatMs(int ms) {
    if (ms >= 1000 && ms % 1000 == 0) return '${ms ~/ 1000} s';
    if (ms >= 1000) return '${(ms / 1000).toStringAsFixed(1).replaceAll('.', ',')} s';
    return '$ms ms';
  }
}
