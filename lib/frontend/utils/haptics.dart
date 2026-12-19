import 'package:flutter/services.dart';

/// Zentrales haptisches Feedback.
///
/// [enabled] wird aus den Einstellungen übernommen und kann in Tests
/// abgeschaltet werden.
class Haptics {
  static bool enabled = true;

  /// Kurzes, sanftes Feedback (z. B. beim Tippen auf eine IR-Taste).
  static void tap() {
    if (enabled) HapticFeedback.selectionClick();
  }

  /// Spürbarer Impuls (z. B. für Schaltflächen und Bestätigungen).
  static void press() {
    if (enabled) HapticFeedback.lightImpact();
  }

  /// Kräftiger Impuls (z. B. für den Start des TV-Killers).
  static void heavy() {
    if (enabled) HapticFeedback.mediumImpact();
  }
}
