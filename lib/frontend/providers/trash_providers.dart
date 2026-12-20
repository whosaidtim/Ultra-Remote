import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/models/remote_device.dart';
import 'app_providers.dart';

/// Alle gelöschten Fernbedienungen im Papierkorb (samt Tasten).
final trashedRemotesProvider = FutureProvider<List<RemoteWithKeys>>(
  (ref) => ref.watch(remoteRepositoryProvider).getTrashedRemotesWithKeys(),
);

/// Anzahl der Fernbedienungen im Papierkorb.
final trashedRemotesCountProvider = FutureProvider<int>((ref) async {
  final trashed = await ref.watch(trashedRemotesProvider.future);
  return trashed.length;
});

/// Aktualisiert Papierkorb-Liste und -Zähler nach einer Aktion
/// (Verschieben, Wiederherstellen, endgültiges Löschen oder Leeren).
void invalidateTrashProviders(WidgetRef ref) {
  ref.invalidate(trashedRemotesProvider);
  ref.invalidate(trashedRemotesCountProvider);
}
