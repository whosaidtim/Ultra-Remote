import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:material_ui/material_ui.dart';

import '../../backend/catalog/catalog_repository.dart';
import '../../backend/database/app_database.dart';
import '../../backend/exchange/ultraremote_service.dart';
import '../../backend/ir/ir_encoder_registry.dart';
import '../../backend/ir/ir_validation_exception.dart';
import '../../backend/models/app_settings.dart';
import '../../backend/models/ir_code.dart';
import '../../backend/models/ir_signal.dart';
import '../../backend/platform/file_intent_channel.dart';
import '../../backend/platform/ir_transmitter.dart';
import '../../backend/repositories/macro_repository.dart';
import '../../backend/repositories/remote_repository.dart';
import '../../backend/repositories/room_repository.dart';
import '../../backend/repositories/settings_repository.dart';
import '../../backend/repositories/sort_repository.dart';

// ---------------------------------------------------------------------
// Infrastruktur (wird in main() überschrieben)
// ---------------------------------------------------------------------

/// Lokale Drift-Datenbank; wird in `main()` mit `AppDatabase.defaults()`
/// überschrieben.
final databaseProvider = Provider<AppDatabase>(
  (ref) => throw UnimplementedError('databaseProvider wurde nicht überschrieben.'),
);

/// Einstellungs-Repository; wird in `main()` überschrieben.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => throw UnimplementedError(
    'settingsRepositoryProvider wurde nicht überschrieben.',
  ),
);

/// Gerätekatalog; ist `null`, bis die heruntergeladene Datenbank
/// eingerichtet und in `main()` (oder später per Download) gesetzt wurde.
final catalogRepositoryProvider = StateProvider<CatalogRepository?>(
  (ref) => null,
);

// ---------------------------------------------------------------------
// Repositories
// ---------------------------------------------------------------------

final roomRepositoryProvider = Provider<RoomRepository>(
  (ref) => RoomRepository(ref.watch(databaseProvider)),
);

final remoteRepositoryProvider = Provider<RemoteRepository>(
  (ref) => RemoteRepository(ref.watch(databaseProvider)),
);

final sortRepositoryProvider = Provider<SortRepository>(
  (ref) => SortRepository(ref.watch(databaseProvider)),
);

final macroRepositoryProvider = Provider<MacroRepository>(
  (ref) => MacroRepository(ref.watch(databaseProvider)),
);

final exchangeServiceProvider = Provider<UltraRemoteService>(
  (ref) => UltraRemoteService(
    roomsRepo: ref.watch(roomRepositoryProvider),
    remotesRepo: ref.watch(remoteRepositoryProvider),
    macrosRepo: ref.watch(macroRepositoryProvider),
  ),
);

// ---------------------------------------------------------------------
// IR-Hardware und Einstellungen
// ---------------------------------------------------------------------

final irTransmitterProvider = Provider<IrTransmitter>((ref) => IrTransmitter());

final fileIntentChannelProvider = Provider<FileIntentChannel>(
  (ref) => FileIntentChannel(),
);

/// Ergebnis der Hardware-Prüfung (`hasIrEmitter` + Frequenzbereiche).
final hardwareInfoProvider = FutureProvider<IrHardwareInfo>(
  (ref) => ref.watch(irTransmitterProvider).probeHardware(),
);

/// Lädt die App-Einstellungen und speichert Änderungen.
class SettingsController extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() async =>
      ref.watch(settingsRepositoryProvider).load();

  /// Wendet [transform] auf die aktuellen Einstellungen an und speichert sie.
  Future<void> apply(AppSettings Function(AppSettings current) transform) async {
    final current = state.value ?? const AppSettings();
    final next = transform(current);
    state = AsyncData(next);
    await ref.read(settingsRepositoryProvider).save(next);
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

/// Aktuelle Einstellungen mit Standardwerten, solange sie noch laden.
final effectiveSettingsProvider = Provider<AppSettings>(
  (ref) => ref.watch(settingsProvider).value ?? const AppSettings(),
);

/// Theme-Modus für `MaterialApp`.
final themeModeProvider = Provider<ThemeMode>((ref) {
  final preference = ref.watch(effectiveSettingsProvider).themePreference;
  switch (preference) {
    case AppThemePreference.system:
      return ThemeMode.system;
    case AppThemePreference.light:
      return ThemeMode.light;
    case AppThemePreference.dark:
      return ThemeMode.dark;
  }
});

/// Ergebnis eines Sendeversuchs (für Fehlermeldungen in Snackbars).
class IrSendOutcome {
  final bool ok;
  final String? errorMessage;

  const IrSendOutcome({required this.ok, this.errorMessage});
}

/// Kodiert einen `IrCode` und sendet ihn über den nativen IR-Blaster.
class IrSendService {
  final IrTransmitter transmitter;
  final IrEncoderRegistry registry;

  IrSendService({
    required this.transmitter,
    IrEncoderRegistry? registry,
  }) : registry = registry ?? IrEncoderRegistry.instance;

  Future<IrSendOutcome> sendCode(IrCode code) async {
    final IrSignal signal;
    try {
      signal = registry.compile(code);
    } on IrValidationException catch (error) {
      return IrSendOutcome(ok: false, errorMessage: error.message);
    }
    return sendSignal(signal);
  }

  Future<IrSendOutcome> sendSignal(IrSignal signal) async {
    try {
      await transmitter.transmit(signal);
      return const IrSendOutcome(ok: true);
    } on IrTransmissionException catch (error) {
      return IrSendOutcome(ok: false, errorMessage: error.message);
    } catch (_) {
      return const IrSendOutcome(
        ok: false,
        errorMessage: 'Das IR-Signal konnte nicht gesendet werden.',
      );
    }
  }
}

final irSendServiceProvider = Provider<IrSendService>(
  (ref) => IrSendService(transmitter: ref.watch(irTransmitterProvider)),
);
