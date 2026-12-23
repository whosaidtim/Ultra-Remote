import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/ir/ir_code_describer.dart';
import '../../backend/ir/ir_encoder_registry.dart';
import '../../backend/ir/ir_validation_exception.dart';
import '../../backend/ir/pronto_codec.dart';
import '../../backend/ir/protocol_definition.dart';
import '../../backend/ir/raw_signal_codec.dart';
import '../../backend/models/ir_code.dart';
import '../../backend/util/button_naming.dart';
import '../providers/app_providers.dart';
import '../screens/shared/icon_picker_screen.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Ergebnis des Signal-Editors.
class SignalEditorResult {
  final String label;
  final String? iconKey;
  final IrCode code;

  const SignalEditorResult({
    required this.label,
    required this.iconKey,
    required this.code,
  });
}

/// Öffnet den Dialog zum Erstellen oder Bearbeiten einer Taste mit
/// Protokoll-, Pronto-HEX- oder Raw-Eingabe, Validierung und „Signal testen“.
Future<SignalEditorResult?> showSignalEditorDialog(
  BuildContext context, {
  String? initialLabel,
  String? initialIconKey,
  IrCode? initialCode,
  String title = 'Neue Taste',
}) {
  return showDialog<SignalEditorResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => SignalEditorDialog(
      initialLabel: initialLabel,
      initialIconKey: initialIconKey,
      initialCode: initialCode,
      title: title,
    ),
  );
}

class SignalEditorDialog extends ConsumerStatefulWidget {
  final String? initialLabel;
  final String? initialIconKey;
  final IrCode? initialCode;
  final String title;

  const SignalEditorDialog({
    super.key,
    this.initialLabel,
    this.initialIconKey,
    this.initialCode,
    this.title = 'Neue Taste',
  });

  @override
  ConsumerState<SignalEditorDialog> createState() => _SignalEditorDialogState();
}

class _SignalEditorDialogState extends ConsumerState<SignalEditorDialog> {
  late final TextEditingController _labelController;
  late final TextEditingController _prontoController;
  late final TextEditingController _frequencyController;
  late final TextEditingController _patternController;
  final Map<String, TextEditingController> _protocolControllers =
      <String, TextEditingController>{};

  String? _iconKey;
  bool _iconTouched = false;
  late IrCodeFormat _format;
  late String _protocolId;

  String? _error;
  String? _testMessage;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCode;
    _labelController = TextEditingController(text: widget.initialLabel ?? '');
    _iconKey = widget.initialIconKey;
    _iconTouched = widget.initialIconKey != null;
    // Popup-/Timer-Tasten werden nicht im Signal-Editor bearbeitet
    // (eigene Dialoge im Editor-Panel) – für sie als Protokoll-Form
    // starten, damit Speichern sie in ein normales Signal wandelt.
    _format = switch (initial?.format) {
      IrCodeFormat.popup || IrCodeFormat.timer || null => IrCodeFormat.protocol,
      _ => initial!.format,
    };

    final registry = IrEncoderRegistry.instance;
    final initialProtocol =
        initial?.format == IrCodeFormat.protocol &&
            initial?.protocolId != null &&
            registry.supports(initial!.protocolId!)
        ? initial.protocolId!
        : 'nec';
    _protocolId = initialProtocol;
    _initProtocolControllers(initialProtocol, initial?.params);

    _prontoController = TextEditingController(
      text: initial?.format == IrCodeFormat.pronto
          ? (initial?.prontoHex ?? '')
          : '',
    );
    final freq = initial?.frequencyHz ?? RawSignalCodec.defaultFrequencyHz;
    _frequencyController = TextEditingController(text: '$freq');
    _patternController = TextEditingController(
      text: initial?.format == IrCodeFormat.raw
          ? (initial?.pattern ?? const <int>[]).join(' ')
          : '',
    );
  }

  void _initProtocolControllers(
    String protocolId,
    Map<String, dynamic>? params,
  ) {
    for (final controller in _protocolControllers.values) {
      controller.dispose();
    }
    _protocolControllers.clear();
    final definition = IrEncoderRegistry.instance.definitionFor(protocolId);
    if (definition == null) return;
    for (final field in definition.fields) {
      final existing = params?[field.id];
      final String text;
      if (existing != null) {
        text = existing.toString();
      } else if (field.type == IrFieldType.choice) {
        text =
            field.defaultValue?.toString() ??
            (field.options.isEmpty ? '' : field.options.first);
      } else if (field.defaultValue != null &&
          field.type != IrFieldType.boolValue) {
        text = field.defaultValue.toString();
      } else {
        text = '';
      }
      _protocolControllers[field.id] = TextEditingController(text: text);
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    _prontoController.dispose();
    _frequencyController.dispose();
    _patternController.dispose();
    for (final controller in _protocolControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _clearMessages() {
    if (_error != null || _testMessage != null) {
      setState(() {
        _error = null;
        _testMessage = null;
      });
    }
  }

  /// Öffnet die Fullscreen-Symbolauswahl (mit „Kein Symbol“);
  /// bei Abbruch bleibt die Auswahl – und damit auch die Vorschlags-Logik
  /// aus [_onLabelChanged] – unverändert.
  Future<void> _openIconPicker() async {
    final result = await showIconPickerPage(
      context,
      selectedKey: _iconKey,
      allowNone: true,
    );
    if (!mounted || result.cancelled) return;
    setState(() {
      _iconTouched = true;
      _iconKey = result.key;
    });
  }

  void _onLabelChanged(String value) {
    if (_iconTouched) {
      _clearMessages();
      return;
    }
    final suggested = ButtonNaming.describe(value).iconKey;
    setState(() {
      _iconKey = suggested;
      _error = null;
      _testMessage = null;
    });
  }

  /// Baut aus den Formulareingaben einen `IrCode` und validiert ihn.
  IrCode _buildCode() {
    final registry = IrEncoderRegistry.instance;
    switch (_format) {
      case IrCodeFormat.protocol:
        final encoder = registry.encoderFor(_protocolId);
        if (encoder == null) {
          throw const IrValidationException(
            'Das gewählte Protokoll ist unbekannt.',
          );
        }
        final params = <String, dynamic>{};
        for (final field in encoder.definition.fields) {
          final text = _protocolControllers[field.id]?.text.trim() ?? '';
          if (field.type == IrFieldType.choice) {
            final value = text.isEmpty
                ? (field.defaultValue?.toString() ?? '')
                : text;
            if (value.isNotEmpty && value != 'automatisch') {
              params[field.id] = value;
            }
          } else if (text.isNotEmpty) {
            params[field.id] = text;
          }
        }
        // Validierung und Vorschau-Kodierung (verändert keine Toggle-Zustände).
        encoder.encode(params, preview: true);
        return IrCode.protocol(protocolId: _protocolId, params: params);
      case IrCodeFormat.pronto:
        final text = _prontoController.text.trim();
        if (text.isEmpty) {
          throw const IrValidationException(
            'Bitte gib einen Pronto-HEX-Code ein (z. B. „0000 006D 0022 0002 …“).',
          );
        }
        return ProntoCodec.createCode(text);
      case IrCodeFormat.raw:
        return RawSignalCodec.createCode(
          frequencyInput: _frequencyController.text,
          patternInput: _patternController.text,
        );
      case IrCodeFormat.popup:
      case IrCodeFormat.timer:
        // Nicht erreichbar (Init bildet auf Protokoll ab); Fälle
        // nur zur Vollständigkeit des Switches.
        throw const IrValidationException(
          'Diese Taste wird über die Popup-/Timer-Buttons im '
          'Editor bearbeitet.',
        );
    }
  }

  String _validatedLabel() {
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      throw const IrValidationException(
        'Bitte gib eine Bezeichnung für die Taste ein.',
      );
    }
    if (label.length > 80) {
      throw const IrValidationException(
        'Die Bezeichnung darf höchstens 80 Zeichen lang sein.',
      );
    }
    return label;
  }

  Future<void> _testSignal() async {
    Haptics.tap();
    final IrCode code;
    try {
      code = _buildCode();
    } on IrValidationException catch (error) {
      setState(() {
        _error = error.message;
        _testMessage = null;
        _testing = false;
      });
      return;
    }
    setState(() {
      _error = null;
      _testMessage = null;
      _testing = true;
    });
    final signal = IrEncoderRegistry.instance.compile(code, preview: true);
    final outcome = await ref.read(irSendServiceProvider).sendCode(code);
    if (!mounted) return;
    setState(() {
      _testing = false;
      if (outcome.ok) {
        final totalMs = (signal.totalDurationUs / 1000).round();
        _testMessage =
            'Signal gesendet: ${IrEncoderRegistry.instance.definitionFor(code.protocolId ?? '')?.displayName ?? IrCodeDescriber.describe(code)} · '
            '${IrCodeDescriber.formatFrequency(signal.frequencyHz)} · '
            '${signal.pattern.length} Werte · $totalMs ms.';
      } else {
        _error = outcome.errorMessage;
      }
    });
  }

  void _save() {
    Haptics.press();
    try {
      final label = _validatedLabel();
      final code = _buildCode();
      Navigator.of(context)
          .pop(SignalEditorResult(label: label, iconKey: _iconKey, code: code));
    } on IrValidationException catch (error) {
      setState(() {
        _error = error.message;
        _testMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = IconCatalog.keyIcon(_iconKey);
    // Wirksame Höhenbegrenzung für den Dialog: Die Bildschirmhöhe abzüglich
    // der geöffneten Tastatur (viewInsets) und der vertikalen insetPadding
    // des Dialogs (24 oben + 24 unten). Ohne diese Klemmung hatte die
    // ConstrainedBox nur eine Maximalbreite; die Column (mainAxisSize: min)
    // mit dem losen Flexible-Scrollbereich lief bei geöffneter Tastatur um
    // den nicht sichtbaren Rest über („BOTTOM OVERFLOWED“). Die Untergrenze
    // (240) hält Kopf- und Aktionszeile auch bei sehr kleiner Resthöhe
    // (z. B. Querformat mit Tastatur) noch innerhalb der Column, die
    // Obergrenze (760) verhindert überhohe Dialoge auf großen Bildschirmen.
    final dialogMaxHeight =
        (MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom -
                48)
            .clamp(240.0, 760.0)
            .toDouble();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520, maxHeight: dialogMaxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 10, 6),
              child: Row(
                children: <Widget>[
                  Icon(icon ?? Icons.touch_app, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Schließen',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            // Einziger flexibler Bereich: Expanded (strikte Höhe) zwingt den
            // Scrollbereich exakt auf den verbleibenden Platz zwischen
            // Kopfzeile und Aktionszeile, statt ihm die volle Höhe des
            // Formularinhalts zu geben – so bleiben Kopf und Aktionen immer
            // sichtbar und der Dialog läuft bei keiner Höhe über.
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    TextField(
                      controller: _labelController,
                      autofocus: widget.initialLabel == null,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 80,
                      decoration: const InputDecoration(
                        labelText: 'Bezeichnung',
                        hintText: 'z. B. Ein/Aus, Lauter, OK',
                        counterText: '',
                      ),
                      onChanged: _onLabelChanged,
                    ),
                    const SizedBox(height: 10),
                    IconSelectionRow(
                      icon: icon,
                      iconKey: _iconKey,
                      label: _iconKey == null
                          ? 'Kein Symbol'
                          : _iconLabel(_iconKey!),
                      onTap: _openIconPicker,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<IrCodeFormat>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<IrCodeFormat>>[
                          ButtonSegment<IrCodeFormat>(
                            value: IrCodeFormat.protocol,
                            icon: Icon(Icons.memory),
                            label: Text('Protokoll'),
                          ),
                          ButtonSegment<IrCodeFormat>(
                            value: IrCodeFormat.pronto,
                            icon: Icon(Icons.code),
                            label: Text('Pronto'),
                          ),
                          ButtonSegment<IrCodeFormat>(
                            value: IrCodeFormat.raw,
                            icon: Icon(Icons.graphic_eq),
                            label: Text('Raw'),
                          ),
                        ],
                        selected: <IrCodeFormat>{_format},
                        onSelectionChanged: (selection) {
                          Haptics.tap();
                          setState(() {
                            _format = selection.first;
                            _error = null;
                            _testMessage = null;
                          });
                        },
                      ),
                    ),
                    const SizedBox(height: 18),
                    ..._buildFormatFields(scheme),
                    const SizedBox(height: 14),
                    if (_error != null) _MessageBox.error(_error!),
                    if (_testMessage != null)
                      _MessageBox.success(_testMessage!),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              // Aktionszeile: Abbrechen links, Speichern ganz rechts,
              // "Signal testen" mittig daneben – bei schmalem Dialog
              // in einer Zeile darüber (zentriert), darunter
              // Abbrechen/Speichern wie oben.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final testButton = OutlinedButton.icon(
                    onPressed: _testing ? null : _testSignal,
                    icon: _testing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sensors, size: 18),
                    label: const Text('Signal testen'),
                  );
                  final cancelButton = TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Abbrechen'),
                  );
                  final saveButton = FilledButton(
                    onPressed: _save,
                    child: const Text('Speichern'),
                  );
                  if (constraints.maxWidth >= 380) {
                    return Row(
                      children: <Widget>[
                        cancelButton,
                        Expanded(child: Center(child: testButton)),
                        saveButton,
                      ],
                    );
                  }
                  return Column(
                    children: <Widget>[
                      Center(child: testButton),
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          cancelButton,
                          const Spacer(),
                          saveButton,
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _iconLabel(String key) => IconCatalog.labelForKey(key) ?? key;

  List<Widget> _buildFormatFields(ColorScheme scheme) {
    switch (_format) {
      case IrCodeFormat.protocol:
        return _buildProtocolFields(scheme);
      case IrCodeFormat.pronto:
        return <Widget>[
          TextField(
            controller: _prontoController,
            maxLines: 5,
            minLines: 3,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Pronto-HEX-Code',
              hintText: '0000 006D 0022 0002 0157 00AC …',
              helperText: 'Raw-Format (0000) oder gelerntes Raw-Format (0100). Wörter mit je 4 HEX-Zeichen, getrennt durch Leerzeichen.',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => _clearMessages(),
          ),
        ];
      case IrCodeFormat.raw:
        return <Widget>[
          TextField(
            controller: _frequencyController,
            keyboardType: TextInputType.text,
            decoration: const InputDecoration(
              labelText: 'Trägerfrequenz',
              hintText: 'z. B. 38000 oder 38 kHz',
              helperText:
                  'Übliche Werte: 36–40 kHz (Fernbedienungen meist 38 kHz).',
            ),
            onChanged: (_) => _clearMessages(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _patternController,
            maxLines: 6,
            minLines: 4,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Pulsfolge (Mikrosekunden)',
              hintText: '9000 4500 562 562 562 1687 …',
              helperText: 'Puls/Pause-Paare in µs, getrennt durch Leerzeichen, Kommas oder Zeilenumbrüche. Eine gerade Anzahl an Werten ist erforderlich.',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => _clearMessages(),
          ),
        ];
      case IrCodeFormat.popup:
      case IrCodeFormat.timer:
        return <Widget>[
          Text(
            'Diese Taste ist eine Popup-/Timer-Taste und wird über '
            'die Buttons im Editor bearbeitet.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ];
    }
  }

  List<Widget> _buildProtocolFields(ColorScheme scheme) {
    final registry = IrEncoderRegistry.instance;
    final encoders = registry.encoders;
    final definition =
        registry.definitionFor(_protocolId) ?? encoders.first.definition;
    final widgets = <Widget>[
      DropdownMenu<String>(
        key: ValueKey<String>('protocol-$_protocolId'),
        initialSelection: _protocolId,
        expandedInsets: EdgeInsets.zero,
        enableFilter: false,
        label: const Text('Protokoll'),
        dropdownMenuEntries: <DropdownMenuEntry<String>>[
          for (final encoder in encoders)
            DropdownMenuEntry<String>(
              value: encoder.id,
              label: encoder.definition.displayName,
            ),
        ],
        onSelected: (value) {
          if (value == null || value == _protocolId) return;
          Haptics.tap();
          setState(() {
            _protocolId = value;
            _initProtocolControllers(value, null);
            _error = null;
            _testMessage = null;
          });
        },
      ),
    ];
    if (definition.description != null) {
      widgets.add(const SizedBox(height: 10));
      widgets.add(
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            definition.description!,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.35,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    for (final field in definition.fields) {
      widgets.add(const SizedBox(height: 14));
      widgets.add(_buildField(field, scheme));
    }
    return widgets;
  }

  Widget _buildField(IrFieldDef field, ColorScheme scheme) {
    final controller = _protocolControllers[field.id];
    if (controller == null) return const SizedBox.shrink();
    switch (field.type) {
      case IrFieldType.choice:
        final options = field.options.isEmpty
            ? <String>['automatisch']
            : field.options;
        final current = options.contains(controller.text)
            ? controller.text
            : options.first;
        return DropdownMenu<String>(
          key: ValueKey<String>('$_protocolId-${field.id}'),
          initialSelection: current,
          expandedInsets: EdgeInsets.zero,
          enableFilter: false,
          label: Text(field.label),
          helperText: field.helperText,
          dropdownMenuEntries: <DropdownMenuEntry<String>>[
            for (final option in options)
              DropdownMenuEntry<String>(
                value: option,
                label: option == 'automatisch' ? 'Automatisch' : option,
              ),
          ],
          onSelected: (value) {
            if (value == null) return;
            controller.text = value;
            _clearMessages();
          },
        );
      case IrFieldType.boolValue:
        final value = controller.text.toLowerCase() == 'true';
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(field.label),
          subtitle: field.helperText == null ? null : Text(field.helperText!),
          value: value,
          onChanged: (next) {
            controller.text = next ? 'true' : 'false';
            _clearMessages();
          },
        );
      case IrFieldType.hex:
      case IrFieldType.text:
      case IrFieldType.intDecimal:
        return TextField(
          controller: controller,
          maxLength: field.maxLength,
          maxLines: field.maxLines ?? 1,
          textCapitalization: field.type == IrFieldType.hex
              ? TextCapitalization.characters
              : TextCapitalization.none,
          inputFormatters: field.type == IrFieldType.intDecimal
              ? <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
                ]
              : null,
          style: TextStyle(
            fontFamily:
                field.type == IrFieldType.hex ||
                    field.type == IrFieldType.intDecimal
                ? 'monospace'
                : null,
            fontSize: 15,
          ),
          decoration: InputDecoration(
            labelText: field.label,
            hintText: field.hint,
            helperText: field.helperText,
            counterText: '',
          ),
          onChanged: (_) => _clearMessages(),
        );
    }
  }
}

class _MessageBox extends StatelessWidget {
  final String message;
  final bool error;

  const _MessageBox.error(this.message) : error = true;

  const _MessageBox.success(this.message) : error = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = error
        ? scheme.errorContainer
        : scheme.secondaryContainer;
    final foreground = error
        ? scheme.onErrorContainer
        : scheme.onSecondaryContainer;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            error ? Icons.error_outline : Icons.check_circle_outline,
            size: 20,
            color: foreground,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: foreground, fontSize: 13.5, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
