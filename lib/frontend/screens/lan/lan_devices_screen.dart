import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../backend/lan/android_tv_lan_adapter.dart';
import '../../../backend/lan/lan_device.dart';
import '../../../backend/lan/lan_discovery.dart';
import '../../dialogs/room_picker_dialog.dart';
import '../../providers/home_providers.dart';
import '../../providers/lan_providers.dart';
import '../../widgets/lan_device_icon.dart';
import '../../utils/feedback.dart';

/// Vollbild-Route der Smart-Fernbedienungen; der reguläre
/// Einstieg ist das Bottom-Sheet aus dem Hinzufügen-Flow.
class LanDevicesScreen extends ConsumerWidget {
  /// Raum, dem neu gekoppelte/hinzugefügte Geräte zugeordnet
  /// werden (aus dem „Fernbedienung hinzufügen“-Flow eines Raums).
  final String? initialRoomId;

  const LanDevicesScreen({super.key, this.initialRoomId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: SafeArea(
        child: LanDevicesSheet(initialRoomId: initialRoomId),
      ),
    );
  }
}

/// Inhalt für die Smart-Fernbedienungen als Bottom-Sheet:
/// gespeicherte Geräte öffnen, im Netz suchen (mDNS),
/// neue Geräte per TLS-Kopplung mit 6-stelligem TV-Code
/// verbinden und Räumen zuordnen.
class LanDevicesSheet extends ConsumerStatefulWidget {
  final String? initialRoomId;

  /// Wird gesetzt, wenn ein Gerät geöffnet wird (Sheet schließt
  /// sich dann selbst und der Aufrufer navigiert weiter).
  final ValueChanged<String>? onOpenDevice;

  const LanDevicesSheet({super.key, this.initialRoomId, this.onOpenDevice});

  @override
  ConsumerState<LanDevicesSheet> createState() => _LanDevicesSheetState();
}

class _LanDevicesSheetState extends ConsumerState<LanDevicesSheet> {
  StreamSubscription<LanDevice>? _discoverySubscription;
  late final LanDiscoveryService _discovery;
  final Map<String, LanDevice> _found = <String, LanDevice>{};
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    // Discovery vorab sichern: ref ist in dispose() unzulässig.
    _discovery = ref.read(lanDiscoveryServiceProvider);
    _startDiscovery();
  }

  @override
  void dispose() {
    _discoverySubscription?.cancel();
    unawaited(_discovery.stop());
    super.dispose();
  }

  void _startDiscovery() {
    _discoverySubscription?.cancel();
    setState(() {
      _searching = true;
      _found.clear();
    });
    _discoverySubscription = _discovery.discover().listen(
      (device) {
        if (!mounted) return;
        setState(() => _found[device.id] = device);
      },
      onError: (_) {
        if (mounted) setState(() => _searching = false);
      },
    );
  }

  Future<void> _pair(LanDevice device) async {
    final pairingService = AndroidTvPairingService(
      device: device,
      certStore: ref.read(lanCertificateStoreProvider),
      certService: ref.read(lanCertificateServiceProvider),
    );
    final paired = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _PairingDialog(service: pairingService),
    );
    await pairingService.dispose();
    if (paired == true) {
      await ref
          .read(lanDevicesProvider.notifier)
          .upsert(
            device.copyWith(
              paired: true,
              roomId: widget.initialRoomId,
              clearRoom: widget.initialRoomId == null,
            ),
          );
      if (mounted) {
        showAppSnackBar(context, '„${device.name}“ wurde gekoppelt.', success: true);
      }
    }
  }

  Future<void> _addManually() async {
    final nameController = TextEditingController();
    final hostController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Smart-Fernbedienung hinzufügen'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: hostController,
              decoration: const InputDecoration(
                labelText: 'IP-Adresse oder Hostname',
                hintText: '192.168.1.50',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Hinzufügen'),
          ),
        ],
      ),
    );
    final host = hostController.text.trim();
    final name = nameController.text.trim();
    nameController.dispose();
    hostController.dispose();
    if (confirmed != true || host.isEmpty || !mounted) return;
    const port = 6466;
    final device = LanDevice(
      id: LanDevice.stableId(host: host, port: port),
      name: name.isEmpty ? host : name,
      host: host,
      port: port,
      type: LanDeviceType.androidTv,
      roomId: widget.initialRoomId,
    );
    await ref.read(lanDevicesProvider.notifier).upsert(device);
    if (mounted) {
      showAppSnackBar(context, 'Gerät gespeichert. Jetzt koppeln.');
    }
  }

  Future<void> _assignRoom(LanDevice device) async {
    final rooms = ref.read(roomsProvider).value ?? const [];
    final outcome = await showRoomPickerDialog(
      context,
      rooms: rooms,
      currentRoomId: device.roomId,
      title: 'Raum wählen',
    );
    if (outcome == null) return;
    await ref
        .read(lanDevicesProvider.notifier)
        .assignRoom(device.id, outcome.roomId);
  }

  Future<void> _delete(LanDevice device) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('„${device.name}“ entfernen?'),
        content: const Text(
          'Das Gerät und seine Kopplung werden von diesem Gerät '
          'entfernt. Am TV bleibt die Kopplung bestehen.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Entfernen'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(lanCertificateStoreProvider).delete(device.id);
    await ref.read(lanDevicesProvider.notifier).deleteById(device.id);
  }

  /// Kleiner Info-Chip oben rechts auf dem Geräte-Symbol mit
  /// Verbindungsdetails-Popup (IP:Port, Typ und – falls
  /// vorhanden – Modell/MAC/Raum/Status). Gleiches Anker-Popup
  /// mit Fade+Scale wie im TV-Killer und Finder.
  Widget _infoChip(LanDevice device, {String? roomName}) {
    final scheme = Theme.of(context).colorScheme;
    return Builder(
      builder: (buttonContext) => Material(
        color: scheme.surfaceContainerHighest,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () =>
              _showConnectionDetails(buttonContext, device, roomName: roomName),
          customBorder: const CircleBorder(),
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: Tooltip(
              message: 'Verbindungsdetails',
              child: Icon(Icons.info_outline, size: 14),
            ),
          ),
        ),
      ),
    );
  }

  /// Geräte-Symbol mit Info-Chip oben rechts daneben (ohne
  /// Überlappung: eigene 46-dp-Box, Chip rechts neben dem
  /// 24-dp-Symbol, damit es frei sichtbar bleibt).
  Widget _leadingWithInfo(LanDevice device, {String? roomName}) {
    return SizedBox(
      width: 46,
      height: 32,
      child: Stack(
        children: <Widget>[
          Align(
            alignment: Alignment.centerLeft,
            child: LanDeviceIcon(device: device),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: _infoChip(device, roomName: roomName),
          ),
        ],
      ),
    );
  }

  void _showConnectionDetails(
    BuildContext anchorContext,
    LanDevice device, {
    String? roomName,
  }) {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final screenSize = MediaQuery.sizeOf(anchorContext);
    final scheme = Theme.of(anchorContext).colorScheme;
    final cardWidth = screenSize.width - 24 < 280
        ? screenSize.width - 24
        : 280.0;
    var left = anchorRect.left;
    if (left < 12) left = 12;
    final maxLeft = screenSize.width - 12 - cardWidth;
    if (left > maxLeft) left = maxLeft;
    final openAbove = anchorRect.center.dy > screenSize.height / 2;
    final lines = <String>[
      'IP:Port: ${device.host}:${device.port}',
      'Typ: ${lanDeviceTypeLabel(device)}',
      if (device.macAddress != null && device.macAddress!.isNotEmpty)
        'MAC: ${device.macAddress}',
      if (roomName != null && roomName.isNotEmpty) 'Raum: $roomName',
      'Status: ${device.paired ? 'Gekoppelt' : 'Nicht gekoppelt'}',
    ];

    showGeneralDialog<void>(
      context: anchorContext,
      barrierDismissible: true,
      barrierLabel: 'Hinweis schließen',
      barrierColor: Colors.black.withValues(alpha: 0.08),
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Stack(
          children: <Widget>[
            Positioned(
              left: left,
              top: openAbove ? null : anchorRect.bottom + 8,
              bottom: openAbove ? screenSize.height - anchorRect.top + 8 : null,
              width: cardWidth,
              child: Material(
                elevation: 6,
                color: scheme.primaryContainer,
                shadowColor: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Verbindungsdetails',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final line in lines)
                        Text(
                          line,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              alignment: openAbove ? Alignment.bottomLeft : Alignment.topLeft,
              scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
              child: child,
            ),
          ),
    );
  }

  Widget _savedTile(LanDevice device, Map<String, String> roomNames) {
    final roomName = device.roomId == null ? null : roomNames[device.roomId];
    return Card(
      child: ListTile(
        leading: _leadingWithInfo(device, roomName: roomName),
        title: Text(device.name),
        subtitle: Text(
          [
            lanDeviceTypeLabel(device),
            ?roomName,
            device.paired ? 'Gekoppelt' : 'Nicht gekoppelt',
          ].join(' · '),
        ),
        trailing: MenuAnchor(
          builder: (context, controller, child) => IconButton(
            tooltip: 'Optionen',
            onPressed: controller.open,
            icon: const Icon(Icons.more_vert),
          ),
          menuChildren: <Widget>[
            MenuItemButton(
              leadingIcon: const Icon(Icons.meeting_room_outlined),
              onPressed: () => unawaited(_assignRoom(device)),
              child: const Text('Raum zuordnen'),
            ),
            if (!device.paired && device.type == LanDeviceType.androidTv)
              MenuItemButton(
                leadingIcon: const Icon(Icons.link),
                onPressed: () => unawaited(_pair(device)),
                child: const Text('Jetzt koppeln'),
              ),
            MenuItemButton(
              leadingIcon: const Icon(Icons.delete_outline),
              onPressed: () => unawaited(_delete(device)),
              child: const Text('Entfernen'),
            ),
          ],
        ),
        onTap: device.type == LanDeviceType.androidTv
            ? () {
                final onOpen = widget.onOpenDevice;
                if (onOpen != null) {
                  onOpen(device.id);
                } else {
                  context.push('/lan/${device.id}');
                }
              }
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final savedAsync = ref.watch(lanDevicesProvider);
    final saved = savedAsync.value ?? const <LanDevice>[];
    final rooms = ref.watch(roomsProvider).value ?? const [];
    final roomNames = <String, String>{
      for (final room in rooms) room.id: room.name,
    };
    final savedIds = saved.map((device) => device.id).toSet();
    final foundNew = _found.values
        .where((device) => !savedIds.contains(device.id))
        .toList();

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Row(
            children: <Widget>[
              IconButton(
                tooltip: 'Schließen',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Text(
                  'Smart-Fernbedienung',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Erneut suchen',
                onPressed: _startDiscovery,
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'Gerät manuell hinzufügen',
                onPressed: () => unawaited(_addManually()),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: <Widget>[
              Text(
                'Gespeicherte Smart-Fernbedienungen',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (savedAsync.isLoading)
            const Center(child: CircularProgressIndicator())
          else if (saved.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Noch keine Smart-Fernbedienung gespeichert. '
                'Geräte im selben Netzwerk werden unten automatisch gefunden.',
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final device in saved) _savedTile(device, roomNames),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Text(
                'Im Netzwerk entdeckt',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              if (_searching)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (foundNew.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                _searching
                    ? 'Suche läuft … Geräte im selben Netzwerk '
                          'erscheinen hier.'
                    : 'Noch keine Geräte im Netzwerk entdeckt.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            )
          else
            for (final device in foundNew)
              Card(
                child: ListTile(
                  leading: _leadingWithInfo(device),
                  title: Text(device.name),
                  subtitle: Text(lanDeviceTypeLabel(device)),
                  trailing: device.type == LanDeviceType.androidTv
                      ? FilledButton.tonal(
                          onPressed: () => unawaited(_pair(device)),
                          child: const Text('Koppeln'),
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Kopplungs-Dialog: Verbinden, dann 6-stelligen Code vom TV
/// eingeben und mit „Koppeln“ abschließen.
class _PairingDialog extends StatefulWidget {
  final AndroidTvPairingService service;

  const _PairingDialog({required this.service});

  @override
  State<_PairingDialog> createState() => _PairingDialogState();
}

class _PairingDialogState extends State<_PairingDialog> {
  final TextEditingController _codeController = TextEditingController();
  StreamSubscription<LanPairingState>? _subscription;
  LanPairingState _state = LanPairingState.idle;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _subscription = widget.service.stateStream.listen((state) {
      if (!mounted) return;
      setState(() {
        _state = state;
        _error = widget.service.errorMessage;
      });
      if (state == LanPairingState.paired) {
        Navigator.of(context).pop(true);
      }
    });
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      await widget.service.start();
    } on LanRemoteException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Die Kopplung konnte nicht gestartet werden.',
        );
      }
    }
  }

  Future<void> _finish() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.finish(_codeController.text);
    } on LanRemoteException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _state == LanPairingState.waitingForCode;
    final verifying = _state == LanPairingState.verifying;
    return AlertDialog(
      title: const Text('TV koppeln'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (_state == LanPairingState.connecting ||
              _state == LanPairingState.idle)
            const Row(
              children: <Widget>[
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Verbinde mit dem TV … Auf dem TV erscheint '
                    'gleich ein 6-stelliger Code.',
                  ),
                ),
              ],
            )
          else if (waiting || verifying) ...<Widget>[
            const Text(
              'Ein 6-stelliger Code steht jetzt auf dem TV. '
              'Bitte hier eingeben:',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _codeController,
              autofocus: true,
              keyboardType: TextInputType.text,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Code vom TV',
                hintText: 'z. B. A1B2C3',
              ),
              onSubmitted: (_) => unawaited(_finish()),
            ),
          ] else if (_state == LanPairingState.failed)
            Text(_error ?? 'Die Kopplung ist fehlgeschlagen.')
          else
            const Text('Kopplung abgeschlossen.'),
          if (_error != null && _error!.isNotEmpty && waiting)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  final dialogContext = context;
                  await widget.service.cancel();
                  if (!dialogContext.mounted) return;
                  Navigator.of(dialogContext).pop(false);
                },
          child: const Text('Abbrechen'),
        ),
        if (waiting || verifying)
          FilledButton(
            onPressed: _busy ? null : () => unawaited(_finish()),
            child: Text(verifying ? 'Prüfe …' : 'Koppeln'),
          ),
      ],
    );
  }
}
