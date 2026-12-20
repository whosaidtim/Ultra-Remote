import 'package:material_ui/material_ui.dart';

import '../providers/app_providers.dart';

/// Zeigt eine Snackbar mit deutscher Meldung; Fehler erscheinen in der
/// Fehlerfarbe.
void showAppSnackBar(
  BuildContext context,
  String message, {
  SnackBarAction? action,
  bool error = false,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final scheme = Theme.of(context).colorScheme;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        // Fehler-Snackbars bekommen die passende Vordergrundfarbe
        // zum Fehlerhintergrund (sonst dunkler Text auf Rot).
        content: Text(
          message,
          style: error ? TextStyle(color: scheme.onErrorContainer) : null,
        ),
        action: action,
        backgroundColor: error ? scheme.errorContainer : null,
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
