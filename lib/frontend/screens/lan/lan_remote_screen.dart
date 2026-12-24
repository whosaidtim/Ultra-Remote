import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_icons/simple_icons.dart';

import '../../../backend/lan/android_tv_lan_adapter.dart';
import '../../../backend/lan/android_tv_messages.dart';
import '../../../backend/lan/lan_device.dart';
import '../../../backend/lan/remote_adapter.dart';
import '../../../backend/lan/wake_on_lan.dart';
import '../../../backend/platform/lan_speech.dart';
import '../../providers/home_providers.dart';
import '../../widgets/lan_device_icon.dart';
import '../../providers/lan_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';

/// Steuerungsart der Smart-Fernbedienung.
enum LanControlMode { swipe, dpad }

/// Google-TV-artige Fernbedienung für Smart-Geräte (Android TV /
/// Google TV): Geräte-Pill oben, wahlweise großes Touchpad
/// („Wischen zum Navigieren, Tippen zum Auswählen“) oder
/// D-Pad-Kreis, darunter Zurück/Home/Mikrofon sowie
/// Stumm/Leiser/Lauter. Nur für Smart-Fernbedienungen, nicht für IR.
class LanRemoteScreen extends ConsumerStatefulWidget {
  final String deviceId;

  /// Anzeige-Name der Pill, solange kein Geräte-Datensatz
  /// geladen ist (Test-Einstieg).
  final String? initialLabel;

  /// Adapter direkt übergeben (Tests); sonst per Provider.
  final DeviceRemoteAdapter? adapterOverride;

  /// Spracherkennung direkt übergeben (Tests).
  final LanSpeechService? speechOverride;

  const LanRemoteScreen({
    super.key,
    required this.deviceId,
    this.initialLabel,
    this.adapterOverride,
    this.speechOverride,
  });

  @override
  ConsumerState<LanRemoteScreen> createState() => _LanRemoteScreenState();
}

class _LanRemoteScreenState extends ConsumerState<LanRemoteScreen> {
  late final DeviceRemoteAdapter _adapter;
  late final LanSpeechService _speech;
  LanControlMode _mode = LanControlMode.swipe;
  bool _connected = false;
  bool _menuOpen = false;
  bool _listening = false;
  MediaInfo _media = MediaInfo.empty;
  String? _heardText;
  double _swipeDx = 0;
  double _swipeDy = 0;
  Timer? _volumeTimer;
  Timer? _heardTimer;
  Timer? _nowPlayingTimer;
  final Map<int, bool> _zoneOn = <int, bool>{1: true, 2: false, 3: false};
  final MenuController _menuController = MenuController();
  final List<StreamSubscription<dynamic>> _subscriptions =
      <StreamSubscription<dynamic>>[];

  static const double _swipeThreshold = 56;

  @override
  void initState() {
    super.initState();
    _adapter =
        widget.adapterOverride ??
        ref.read(lanAdapterProvider(widget.deviceId));
    _speech = widget.speechOverride ?? ref.read(lanSpeechServiceProvider);
    _connected = _adapter.isConnected;
    _media = _adapter.currentMedia;
    _mode = _adapter.capabilities.supportsTouchpad
        ? LanControlMode.swipe
        : LanControlMode.dpad;
    if (_adapter.capabilities.supportsNowPlaying) {
      _nowPlayingTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        unawaited(_refreshNowPlaying());
      });
    }
    _subscriptions.add(
      _adapter.mediaStream.listen((media) {
        if (mounted) setState(() => _media = media);
      }),
    );
    _subscriptions.add(
      _adapter.connectionStream.listen((connected) {
        if (mounted) setState(() => _connected = connected);
      }),
    );
    if (!_adapter.isConnected) {
      unawaited(_connect());
    }
  }

  @override
  void dispose() {
    _volumeTimer?.cancel();
    _heardTimer?.cancel();
    _nowPlayingTimer?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }

  Future<void> _connect() async {
    try {
      await _adapter.connect();
      await _markPaired();
      await _refreshNowPlaying();
    } on LanRemoteException catch (error) {
      if (mounted) _showConnectError(error.message);
    } catch (_) {
      if (mounted) {
        _showConnectError('Verbindung zum Gerät konnte nicht aufgebaut werden.');
      }
    }
  }

  void _showConnectError(String message) {
    final needsRepair =
        message.contains('erneut koppeln') ||
        message.contains('abgelehnt') ||
        message.contains('Token');
    showAppSnackBar(
      context,
      message,
      error: true,
      action: needsRepair
          ? SnackBarAction(
              label: 'Erneut koppeln',
              onPressed: () => context.push('/lan'),
            )
          : null,
    );
  }

  Future<void> _refreshNowPlaying() async {
    try {
      final media = await _adapter.refreshNowPlaying();
      if (mounted && media.hasData) setState(() => _media = media);
    } catch (_) {
      // Standby/keine Wiedergabe – Now-Playing bleibt wie bisher.
    }
  }

  LanDevice? _currentDevice() {
    try {
      final devices = ref.read(lanDevicesProvider).value ?? const <LanDevice>[];
      for (final device in devices) {
        if (device.id == widget.deviceId) return device;
      }
    } catch (_) {
      // Provider nicht verfügbar (Tests) – einfach weitermachen.
    }
    return null;
  }

  Future<void> _markPaired() async {
    if (widget.adapterOverride != null) return;
    final device = _currentDevice();
    if (device == null || device.paired) return;
    try {
      await ref
          .read(lanDevicesProvider.notifier)
          .upsert(device.copyWith(paired: true));
    } catch (_) {
      // Read-only in Tests – ignorieren.
    }
  }

  Future<void> _powerPressed() async {
    final caps = _adapter.capabilities;
    final device = _currentDevice();
    if (!_connected &&
        caps.supportsWakeOnLan &&
        device?.macAddress != null &&
        device!.macAddress!.isNotEmpty) {
      try {
        await WakeOnLanService().send(device.macAddress!);
        if (mounted) {
          showAppSnackBar(context, 'Aufweck-Signal gesendet.', success: true);
        }
        await Future<void>.delayed(const Duration(seconds: 1));
        if (mounted) await _connect();
        return;
      } on LanRemoteException catch (error) {
        if (mounted) showAppSnackBar(context, error.message, error: true);
        return;
      }
    }
    await _sendKey(RemoteKey.power);
  }

  Future<void> _selectInput(String inputId) async {
    try {
      await _adapter.selectInput(inputId);
    } on LanRemoteException catch (error) {
      if (mounted) showAppSnackBar(context, error.message, error: true);
    }
  }

  Future<void> _toggleZone(int zone) async {
    final next = !(_zoneOn[zone] ?? zone == 1);
    try {
      await _adapter.setZonePower(zone, next);
      if (mounted) setState(() => _zoneOn[zone] = next);
    } on LanRemoteException catch (error) {
      if (mounted) showAppSnackBar(context, error.message, error: true);
    }
  }

  Future<void> _sendKey(RemoteKey key) async {
    try {
      await _adapter.sendKey(key);
    } on LanRemoteException catch (error) {
      if (mounted) showAppSnackBar(context, error.message, error: true);
    }
  }

  Future<void> _sendTextWithFallback(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    try {
      await _adapter.sendText(trimmed);
    } on LanRemoteException catch (error) {
      // Fallback: Manche Apps nutzen eine eigene Tastatur –
      // dann wenigstens Eingabe (OK/Enter) an das Gerät senden.
      try {
        await _adapter.sendKey(RemoteKey.select);
      } catch (_) {
        // Verbindung fehlt – Fehlermeldung unten zeigt den Grund.
      }
      if (mounted) {
        showAppSnackBar(
          context,
          '${error.message} Enter wurde stattdessen gesendet.',
          error: true,
        );
      }
    }
  }

  Future<void> _listenOnce() async {
    if (_listening) return;
    setState(() => _listening = true);
    try {
      final text = await _speech.listenOnce();
      if (!mounted) return;
      if (text == null || text.trim().isEmpty) {
        showAppSnackBar(context, 'Nichts erkannt. Bitte erneut versuchen.');
        return;
      }
      setState(() => _heardText = text.trim());
      _heardTimer?.cancel();
      _heardTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _heardText = null);
      });
      await _sendTextWithFallback(text.trim());
    } on LanRemoteException catch (error) {
      if (mounted) showAppSnackBar(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<void> _showKeyboardDialog() async {
    final textController = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Text an TV senden'),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Text',
            hintText: 'Suchbegriff oder Nachricht',
          ),
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(textController.text),
            child: const Text('Senden'),
          ),
        ],
      ),
    );
    // Erst nach der Dialog-Ausblendung entsorgen, sonst nutzt
    // das schließende Textfeld den Controller weiter.
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 400),
        textController.dispose,
      ),
    );
    if (text != null && mounted) {
      await _sendTextWithFallback(text);
    }
  }

  Future<void> _selectDevice() async {
    final devices = ref.read(lanDevicesProvider).value ?? const <LanDevice>[];
    if (!mounted) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        children: <Widget>[
          for (final device in devices)
            ListTile(
              leading: LanDeviceIcon(device: device),
              title: Text(device.name),
              subtitle: Text(lanDeviceTypeLabel(device)),
              trailing: device.id == widget.deviceId
                  ? Icon(Icons.check, color: Theme.of(sheetContext).colorScheme.primary)
                  : null,
              onTap: () => Navigator.of(sheetContext).pop(device.id),
            ),
          if (devices.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Keine gespeicherten Smart-Fernbedienungen gefunden.',
              ),
            ),
        ],
      ),
    );
    if (picked != null && picked != widget.deviceId && mounted) {
      context.go('/lan/$picked');
    }
  }

  void _onSwipeUpdate(DragUpdateDetails details) {
    _swipeDx += details.delta.dx;
    _swipeDy += details.delta.dy;
    final absDx = _swipeDx.abs();
    final absDy = _swipeDy.abs();
    if (absDx < _swipeThreshold && absDy < _swipeThreshold) return;
    final RemoteKey key;
    if (absDx >= absDy) {
      key = _swipeDx > 0 ? RemoteKey.dpadRight : RemoteKey.dpadLeft;
    } else {
      key = _swipeDy > 0 ? RemoteKey.dpadDown : RemoteKey.dpadUp;
    }
    _swipeDx = 0;
    _swipeDy = 0;
    Haptics.tap();
    unawaited(_sendKey(key));
  }

  void _startVolumeRepeat(RemoteKey key) {
    final adapter = _adapter;
    if (adapter is AndroidTvLanAdapter) {
      unawaited(adapter.sendLongKey(key, end: false));
    }
    _volumeTimer?.cancel();
    _volumeTimer = Timer.periodic(const Duration(milliseconds: 180), (_) {
      unawaited(_sendKey(key));
    });
  }

  void _stopVolumeRepeat(RemoteKey key) {
    _volumeTimer?.cancel();
    _volumeTimer = null;
    final adapter = _adapter;
    if (adapter is AndroidTvLanAdapter) {
      unawaited(adapter.sendLongKey(key, end: true));
    }
  }

  Widget _circleButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
    double size = 68,
    double iconSize = 28,
    bool active = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Tooltip(
            message: tooltip,
            child: Icon(
              icon,
              size: iconSize,
              color: active ? scheme.primary : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _pillButton(ColorScheme scheme) {
    final devices =
        widget.adapterOverride != null
            ? null
            : ref.watch(lanDevicesProvider).value;
    final rooms =
        widget.adapterOverride != null
            ? null
            : ref.watch(roomsProvider).value;
    String label = widget.initialLabel ?? 'Smart-Fernbedienung';
    LanDevice? foundDevice;
    if (devices != null) {
      for (final device in devices) {
        if (device.id == widget.deviceId) {
          foundDevice = device;
          label = device.name;
          final roomId = device.roomId;
          if (roomId != null && rooms != null) {
            for (final room in rooms) {
              if (room.id == roomId) label = room.name;
            }
          }
          break;
        }
      }
    }
    final pillStyle = FilledButton.styleFrom(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      shape: const StadiumBorder(),
    );
    return MenuAnchor(
      controller: _menuController,
      onOpen: () {
        if (mounted) setState(() => _menuOpen = true);
      },
      onClose: () {
        if (mounted) setState(() => _menuOpen = false);
      },
      style: const MenuStyle(
        minimumSize: WidgetStatePropertyAll<Size>(Size(272, 0)),
      ),
      menuChildren: <Widget>[
        MenuItemButton(
          leadingIcon: const Icon(Icons.devices_outlined),
          onPressed: () => unawaited(_selectDevice()),
          child: const Text('Gerät auswählen'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.tv_off_outlined),
          onPressed: () async {
            await _adapter.disconnect();
            if (mounted && context.canPop()) context.pop();
          },
          child: const Text('Verbindung trennen'),
        ),
        if (_adapter.capabilities.supportsTouchpad ||
            _adapter.capabilities.supportsDpad)
          const Divider(height: 1),
        if (_adapter.capabilities.supportsTouchpad)
          MenuItemButton(
            leadingIcon: const Icon(Icons.swipe),
            onPressed: () => setState(() => _mode = LanControlMode.swipe),
            child: Row(
              children: <Widget>[
                const Expanded(child: Text('Swipe-Steuerung')),
                if (_mode == LanControlMode.swipe)
                  Icon(Icons.check, color: scheme.primary),
              ],
            ),
          ),
        if (_adapter.capabilities.supportsDpad)
          MenuItemButton(
            leadingIcon: const Icon(Icons.explore_outlined),
            onPressed: () => setState(() => _mode = LanControlMode.dpad),
            child: Row(
              children: <Widget>[
                const Expanded(child: Text('D-Pad-Steuerung')),
                if (_mode == LanControlMode.dpad)
                  Icon(Icons.check, color: scheme.primary),
              ],
            ),
          ),
      ],
      builder: (context, controller, child) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: FilledButton.icon(
                onPressed: controller.open,
                style: pillStyle,
                icon: foundDevice != null
                    ? LanDeviceIcon(device: foundDevice, size: 18)
                    : Icon(
                        SimpleIcons.android,
                        size: 18,
                        color: LanDeviceIcon.androidGreen,
                      ),
                label: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: controller.open,
              style: pillStyle.copyWith(
                minimumSize: const WidgetStatePropertyAll<Size>(Size(48, 48)),
                padding: const WidgetStatePropertyAll<EdgeInsets>(
                  EdgeInsets.zero,
                ),
              ),
              child: Icon(
                _menuOpen ? Icons.expand_less : Icons.expand_more,
                size: 22,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _nowPlayingBar(ColorScheme scheme) {
    if (!_adapter.capabilities.supportsNowPlaying || !_media.hasData) {
      return const SizedBox.shrink();
    }
    final title =
        _media.appLabel ??
        _media.appPackage ??
        _media.textFieldLabel ??
        'Aktive App';
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.play_circle_outline, color: scheme.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (_media.textFieldLabel != null &&
                    _media.textFieldLabel!.trim().isNotEmpty)
                  Text(
                    _media.textFieldLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _swipePad(ColorScheme scheme) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: _onSwipeUpdate,
      onTap: () {
        Haptics.tap();
        unawaited(_sendKey(RemoteKey.select));
      },
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(48),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.35)),
        ),
        child: Stack(
          children: <Widget>[
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 28,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.swipe,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Zum Navigieren wischen',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.touch_app_outlined,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Zum Auswählen tippen',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dpad(ColorScheme scheme) {
    Widget directionButton(IconData icon, RemoteKey key) {
      return IconButton(
        tooltip: key.name,
        iconSize: 40,
        color: scheme.onSurfaceVariant,
        onPressed: () {
          Haptics.tap();
          unawaited(_sendKey(key));
        },
        icon: Icon(icon),
      );
    }

    return Center(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final diameter = constraints.maxWidth < 340
              ? constraints.maxWidth
              : 340.0;
          return SizedBox.square(
            dimension: diameter,
            child: Stack(
              children: <Widget>[
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: scheme.outlineVariant.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: directionButton(
                      Icons.keyboard_arrow_up,
                      RemoteKey.dpadUp,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: directionButton(
                      Icons.keyboard_arrow_down,
                      RemoteKey.dpadDown,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 14),
                    child: directionButton(
                      Icons.keyboard_arrow_left,
                      RemoteKey.dpadLeft,
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: directionButton(
                      Icons.keyboard_arrow_right,
                      RemoteKey.dpadRight,
                    ),
                  ),
                ),
                Center(
                  child: Material(
                    color: scheme.surfaceContainerHigh,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        Haptics.tap();
                        unawaited(_sendKey(RemoteKey.select));
                      },
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: diameter * 0.42,
                        height: diameter * 0.42,
                        child: const Tooltip(
                          message: 'OK',
                          child: SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _centerContent(ColorScheme scheme) {
    final caps = _adapter.capabilities;
    if (caps.supportsTouchpad && _mode == LanControlMode.swipe) {
      return _swipePad(scheme);
    }
    if (caps.supportsDpad) {
      return _dpad(scheme);
    }
    return _inputsPanel(scheme);
  }

  /// Mitte für Adapter ohne D-Pad/Touchpad: diskrete Eingänge
  /// und (bei AV-Receivern) Zonen-Schalter.
  Widget _inputsPanel(ColorScheme scheme) {
    final caps = _adapter.capabilities;
    final avr = _adapter is AvrRemoteAdapter ? _adapter : null;
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.speaker_outlined,
              size: 48,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            if (_media.hasData) ...<Widget>[
              Text(
                _media.appLabel ?? _media.appPackage ?? 'Bereit',
                style: const TextStyle(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
            ],
            if (caps.discreteInputs.isNotEmpty) ...<Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final input in caps.discreteInputs)
                    FilledButton.tonal(
                      onPressed: () => unawaited(_selectInput(input)),
                      child: Text(input),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            if (avr != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  for (final zone in avr.zones)
                    FilledButton.tonalIcon(
                      onPressed: () => unawaited(_toggleZone(zone)),
                      icon: const Icon(Icons.speaker),
                      label: Text(
                        'Zone $zone ${(_zoneOn[zone] ?? zone == 1) ? 'aus' : 'ein'}',
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _volumePill({
    required IconData icon,
    required String tooltip,
    required RemoteKey key,
    required double width,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: () => unawaited(_sendKey(key)),
      onLongPressStart: (_) => _startVolumeRepeat(key),
      onLongPressEnd: (_) => _stopVolumeRepeat(key),
      child: Material(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: width,
          height: 56,
          child: Tooltip(
            message: tooltip,
            child: Icon(icon, size: 26, color: scheme.onSurface),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Row(
                children: <Widget>[
                  _circleButton(
                    icon: Icons.close,
                    tooltip: 'Schließen',
                    size: 48,
                    iconSize: 24,
                    onPressed: () {
                      if (context.canPop()) context.pop();
                    },
                  ),
                  Expanded(child: Center(child: _pillButton(scheme))),
                  if (_adapter.capabilities.supportsPowerOff ||
                      _adapter.capabilities.supportsWakeOnLan)
                    _circleButton(
                      icon: Icons.power_settings_new,
                      tooltip: 'Ein/Aus',
                      size: 48,
                      iconSize: 24,
                      onPressed: () => unawaited(_powerPressed()),
                    )
                  else
                    const SizedBox(width: 48, height: 48),
                ],
              ),
            ),
            if (!_connected)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextButton.icon(
                  onPressed: _connect,
                  icon: const Icon(Icons.wifi_off, size: 16),
                  label: const Text('Nicht verbunden – tippen zum Verbinden'),
                ),
              ),
            _nowPlayingBar(scheme),
            if (_heardText != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    avatar: const Icon(Icons.mic, size: 16),
                    label: Text(
                      _heardText!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(child: _centerContent(scheme)),
                    if (_adapter.capabilities.supportsKeyboard)
                      Positioned(
                        right: 12,
                        bottom: 12,
                        child: IconButton.filledTonal(
                          tooltip: 'Tastatur',
                          onPressed: _showKeyboardDialog,
                          icon: const Icon(Icons.keyboard_outlined),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_adapter.capabilities.supportsPlayback &&
                !_adapter.capabilities.supportsTouchpad)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _circleButton(
                      icon: Icons.skip_previous,
                      tooltip: 'Zurückspulen',
                      size: 56,
                      onPressed: () =>
                          unawaited(_sendKey(RemoteKey.mediaPrev)),
                    ),
                    const SizedBox(width: 16),
                    _circleButton(
                      icon: Icons.play_arrow,
                      tooltip: 'Wiedergabe/Pause',
                      size: 56,
                      onPressed: () =>
                          unawaited(_sendKey(RemoteKey.mediaPlayPause)),
                    ),
                    const SizedBox(width: 16),
                    _circleButton(
                      icon: Icons.skip_next,
                      tooltip: 'Weiter',
                      size: 56,
                      onPressed: () =>
                          unawaited(_sendKey(RemoteKey.mediaNext)),
                    ),
                  ],
                ),
              ),
            if (_adapter.capabilities.supportsChannels &&
                !_adapter.capabilities.supportsTouchpad)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    _volumePill(
                      icon: Icons.keyboard_arrow_down,
                      tooltip: 'Kanal −',
                      key: RemoteKey.channelDown,
                      width: 132,
                    ),
                    const SizedBox(width: 12),
                    _volumePill(
                      icon: Icons.keyboard_arrow_up,
                      tooltip: 'Kanal +',
                      key: RemoteKey.channelUp,
                      width: 132,
                    ),
                  ],
                ),
              ),
            if (_adapter.capabilities.supportsDpad ||
                _adapter.capabilities.supportsKeyboard)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  if (_adapter.capabilities.supportsDpad)
                    _circleButton(
                    icon: Icons.arrow_back,
                    tooltip: 'Zurück',
                    onPressed: () => unawaited(_sendKey(RemoteKey.back)),
                  ),
                  if (_adapter.capabilities.supportsDpad)
                    Material(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(42),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => unawaited(_sendKey(RemoteKey.home)),
                      borderRadius: BorderRadius.circular(42),
                      child: SizedBox(
                        width: 124,
                        height: 84,
                        child: Tooltip(
                          message: 'Start',
                          child: Icon(
                            Icons.home,
                            size: 34,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_adapter.capabilities.supportsKeyboard)
                    _circleButton(
                    icon: _listening ? Icons.mic : Icons.mic_none,
                    tooltip: 'Spracheingabe',
                    active: _listening,
                    onPressed: () => unawaited(_listenOnce()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (_adapter.capabilities.supportsVolume)
              Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  _volumePill(
                    icon: Icons.volume_off,
                    tooltip: 'Stumm',
                    key: RemoteKey.mute,
                    width: 84,
                  ),
                  _volumePill(
                    icon: Icons.volume_down,
                    tooltip: 'Leiser',
                    key: RemoteKey.volumeDown,
                    width: 132,
                  ),
                  _volumePill(
                    icon: Icons.volume_up,
                    tooltip: 'Lauter',
                    key: RemoteKey.volumeUp,
                    width: 132,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
