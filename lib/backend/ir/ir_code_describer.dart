import '../models/ir_code.dart';
import 'ir_encoder_registry.dart';

/// Erzeugt kurze, deutsche Beschreibungen für IR-Codes (für Tastenlisten,
/// Makros und Übersichten).
class IrCodeDescriber {
  static String describe(IrCode code, {IrEncoderRegistry? registry}) {
    final reg = registry ?? IrEncoderRegistry.instance;
    switch (code.format) {
      case IrCodeFormat.protocol:
        final protocolId = code.protocolId ?? '';
        final definition = reg.definitionFor(protocolId);
        final name = definition?.displayName ?? protocolId;
        if (definition == null) return name;
        final parts = <String>[];
        for (final field in definition.fields) {
          final value = code.params[field.id];
          if (value == null) continue;
          final text = value.toString().trim();
          if (text.isEmpty) continue;
          parts.add('${_shortLabel(field.label)}: $text');
        }
        return parts.isEmpty ? name : '$name · ${parts.join(' · ')}';
      case IrCodeFormat.raw:
        final pattern = code.pattern ?? const <int>[];
        final totalMs =
            (pattern.fold<int>(0, (sum, value) => sum + value) / 1000).round();
        return 'Raw · ${formatFrequency(code.frequencyHz ?? 0)} · '
            '${pattern.length} Werte · $totalMs ms';
      case IrCodeFormat.pronto:
        final pattern = code.pattern ?? const <int>[];
        return 'Pronto-HEX · ${formatFrequency(code.frequencyHz ?? 0)} · '
            '${pattern.length} Werte';
      case IrCodeFormat.popup:
        final entries = code.params['entries'];
        final count = entries is List ? entries.length : 0;
        return 'Popup-Tasten · $count';
      case IrCodeFormat.timer:
        final minutes = code.params['minutes'];
        return minutes is int ? 'Timer · $minutes Min.' : 'Timer-Taste';
    }
  }

  /// Formatiert eine Frequenz kompakt (z. B. `38 kHz`, `38,0 kHz`).
  static String formatFrequency(int frequencyHz) {
    final khz = frequencyHz / 1000;
    if (khz == khz.roundToDouble()) return '${khz.round()} kHz';
    return '${khz.toStringAsFixed(1).replaceAll('.', ',')} kHz';
  }

  static String _shortLabel(String label) {
    return label.replaceAll(RegExp(r'\s*\(.*\)\s*$'), '').trim();
  }
}
