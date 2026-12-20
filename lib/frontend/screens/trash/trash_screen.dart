import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/models/remote_device.dart';
import '../../dialogs/common_dialogs.dart';
import '../../providers/app_providers.dart';
import '../../providers/trash_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../utils/icon_catalog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ir_hardware_banner.dart';

/// Papierkorb: gelöschte Fernbedienungen wiederherstellen oder endgültig
/// löschen.
class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  /// Deutsches Kurzformat für das Löschdatum (z. B. `20.12.2026 14:05`).
  static String _formatDeletedAt(DateTime date) {
    final local = date.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(local.day)}.${two(local.month)}.${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _restoreRemote(
    BuildContext context,
    WidgetRef ref,
    RemoteDevice remote,
  ) async {
    Haptics.tap();
    try {
      await ref.read(remoteRepositoryProvider).restoreRemote(remote.id);
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Die Fernbedienung konnte nicht wiederhergestellt werden.',
          error: true,
        );
      }
      return;
    }
    invalidateTrashProviders(ref);
    if (context.mounted) {
      showAppSnackBar(context, '„${remote.name}“ wiederhergestellt.');
    }
  }

  Future<void> _deleteForever(
    BuildContext context,
    WidgetRef ref,
    RemoteDevice remote,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Endgültig löschen?',
      message:
          '„${remote.name}“ wird unwiderruflich endgültig gelöscht. '
          'Die Fernbedienung ist danach nicht mehr im Papierkorb und kann '
          'nicht mehr wiederhergestellt werden.',
      confirmLabel: 'Endgültig löschen',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(remoteRepositoryProvider).deleteRemote(remote.id);
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Die Fernbedienung konnte nicht endgültig gelöscht werden.',
          error: true,
        );
      }
      return;
    }
    invalidateTrashProviders(ref);
    if (context.mounted) {
      showAppSnackBar(context, '„${remote.name}“ endgültig gelöscht.');
    }
  }

  Future<void> _emptyTrash(BuildContext context, WidgetRef ref) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Papierkorb leeren?',
      message:
          'Alle gelöschten Fernbedienungen werden endgültig gelöscht '
          'und können danach nicht mehr wiederhergestellt werden.',
      confirmLabel: 'Papierkorb leeren',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref.read(remoteRepositoryProvider).emptyTrash();
    } catch (_) {
      if (context.mounted) {
        showAppSnackBar(
          context,
          'Der Papierkorb konnte nicht geleert werden.',
          error: true,
        );
      }
      return;
    }
    invalidateTrashProviders(ref);
    if (context.mounted) {
      showAppSnackBar(context, 'Papierkorb geleert.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trashedAsync = ref.watch(trashedRemotesProvider);
    final trashed = trashedAsync.value ?? const <RemoteWithKeys>[];
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Papierkorb'),
        actions: <Widget>[
          if (trashed.isNotEmpty)
            TextButton(
              onPressed: () {
                Haptics.tap();
                _emptyTrash(context, ref);
              },
              child: Text('Leeren', style: TextStyle(color: scheme.error)),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          Expanded(
            child: trashedAsync.isLoading && trashed.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : trashedAsync.hasError && trashed.isEmpty
                ? EmptyState(
                    icon: Icons.error_outline,
                    title: 'Papierkorb konnte nicht geladen werden.',
                    message: 'Beim Laden der gelöschten Fernbedienungen ist ein Fehler aufgetreten.',
                    action: FilledButton.tonal(
                      onPressed: () {
                        Haptics.tap();
                        invalidateTrashProviders(ref);
                      },
                      child: const Text('Erneut versuchen'),
                    ),
                  )
                : trashed.isEmpty
                ? const EmptyState(
                    icon: Icons.delete_outline,
                    title: 'Papierkorb ist leer',
                    message: 'Gelöschte Fernbedienungen landen hier und können später wiederhergestellt oder endgültig gelöscht werden.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    itemCount: trashed.length,
                    itemBuilder: (context, index) {
                      final device = trashed[index].device;
                      return RepaintBoundary(
                        key: ValueKey<String>('trash-${device.id}'),
                        child: Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                            child: Row(
                              children: <Widget>[
                                Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(
                                    IconCatalog.deviceIcon(device.iconKey),
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        device.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15.5,
                                            ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        device.deletedAt != null
                                            ? 'Gelöscht am ${_formatDeletedAt(device.deletedAt!)}'
                                            : 'Gelöscht',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Wiederherstellen',
                                  icon: const Icon(Icons.restore),
                                  onPressed: () =>
                                      _restoreRemote(context, ref, device),
                                ),
                                IconButton(
                                  tooltip: 'Endgültig löschen',
                                  icon: Icon(
                                    Icons.delete_forever,
                                    color: scheme.error,
                                  ),
                                  onPressed: () {
                                    Haptics.tap();
                                    _deleteForever(context, ref, device);
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
