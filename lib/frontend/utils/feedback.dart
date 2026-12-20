import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';

/// Zeigt eine Snackbar mit deutscher Meldung; Fehler erscheinen in der
/// Fehlerfarbe, Erfolge als grüne Meldung mit weißer Schrift.
/// Über [content] lässt sich ein eigenes Inhalt-Widget (z. B.
/// zweizeilig mit fetter Kopfzeile) übergeben; [message] bleibt
/// dann nur der semantische Text.
void showAppSnackBar(
  BuildContext context,
  String message, {
  SnackBarAction? action,
  bool error = false,
  bool success = false,
  Widget? content,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final scheme = Theme.of(context).colorScheme;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // Fehler-/Erfolgs-Snackbars bekommen die passende
        // Vordergrundfarbe zum Hintergrund (sonst dunkler Text
        // auf Rot bzw. Grün).
        content:
            content ??
            Text(
              message,
              style: error
                  ? TextStyle(color: scheme.onErrorContainer)
                  : success
                  ? const TextStyle(color: Colors.white)
                  : null,
            ),
        action: action,
        backgroundColor: error
            ? scheme.errorContainer
            : success
            ? const Color(0xFF2E7D32)
            : null,
        duration: Duration(seconds: error ? 5 : 3),
      ),
    );
}

/// Zeigt das Ergebnis eines Sendeversuchs an (nur Fehler, damit das Tippen
/// auf Fernbedienungstasten nicht zugeplappert wird).
void showSendOutcome(BuildContext context, IrSendOutcome outcome) {
  if (outcome.ok) return;
  showAppSnackBar(
    context,
    outcome.errorMessage ?? 'Das Signal konnte nicht gesendet werden.',
    error: true,
  );
}
