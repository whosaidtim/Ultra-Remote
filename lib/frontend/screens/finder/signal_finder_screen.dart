import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../backend/ir/ir_encoder_registry.dart';
import '../../../backend/models/catalog_models.dart';
import '../../../backend/models/ir_key.dart';
import '../../../backend/models/remote_device.dart';
import '../../../backend/catalog/catalog_repository.dart';
import '../../../backend/util/button_naming.dart';
import '../../providers/app_providers.dart';
import '../../providers/finder_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ir_button_tile.dart';

/// Signal-Finder: Marke (und optional Modell) wählen und die passenden
/// Fernbedienungen der Datenbank mit den Pflicht-Testtasten durchprobieren.
class SignalFinderScreen extends ConsumerWidget {
  const SignalFinderScreen({super.key});

  static IconData _categoryIcon(String? slug) {
    switch (slug) {
      case 'TVs':
        return Icons.tv;
      case 'SoundBars':
        return Icons.speaker;
      case 'Audio_and_Video_Receivers':
        return Icons.surround_sound;
      case 'Projectors':
        return Icons.videocam;
      case 'ACs':
        return Icons.ac_unit;
      case 'Streaming_Devices':
        return Icons.live_tv;
      case 'Fans':
        return Icons.wind_power;
      case 'LED_Lighting':
        return Icons.lightbulb;
      default:
        return Icons.devices_other;
    }
  }

  static DeviceCategory _mapCategory(String slug) {
    switch (slug) {
      case 'TVs':
        return DeviceCategory.tv;
      case 'SoundBars':
        return DeviceCategory.soundbar;
      case 'Audio_and_Video_Receivers':
        return DeviceCategory.receiver;
      case 'Projectors':
        return DeviceCategory.projector;
      case 'ACs':
        return DeviceCategory.airConditioner;
      case 'Streaming_Devices':
        return DeviceCategory.streaming;
      case 'Fans':
        return DeviceCategory.fan;
      case 'LED_Lighting':
        return DeviceCategory.light;
      default:
        return DeviceCategory.other;
    }
  }

  static Future<void> _send(
    BuildContext context,
    WidgetRef ref,
    CatalogSignal signal,
  ) async {
    Haptics.tap();
    final outcome = await ref.read(irSendServiceProvider).sendCode(signal.code);
    if (!context.mounted) return;
    showSendOutcome(context, outcome);
  }

  static Future<void> _saveDevice(
    BuildContext context,
    WidgetRef ref, {
    required String brandName,
    required CatalogDevice device,
  }) async {
    final catalog = ref.watch(catalogRepositoryProvider);
    if (catalog == null) return;
    final router = GoRouter.of(context);
    final signals = catalog.getSignals(device.id);
    final registry = IrEncoderRegistry.instance;
    final uuid = const Uuid();
    final now = DateTime.now();
    final remoteId = uuid.v4();

    final keys = <IrKey>[];
    for (final signal in signals) {
      try {
        registry.compile(signal.code, preview: true);
      } catch (_) {
        continue;
      }
      final naming = ButtonNaming.describe(signal.name);
      keys.add(
        IrKey(
          id: uuid.v4(),
          remoteId: remoteId,
          label: naming.label,
          iconKey: naming.iconKey,
          position: keys.length,
          code: signal.code,
          createdAt: now,
        ),
      );
    }
    if (keys.isEmpty) {
      showAppSnackBar(
        context,
        'Dieses Gerät enthält keine verwendbaren Signale.',
        error: true,
      );
      return;
    }
    final category = _mapCategory(device.category);
    final name = device.name.toLowerCase().startsWith(brandName.toLowerCase())
        ? device.name
        : '$brandName ${device.name}';
    final remote = RemoteDevice(
      id: remoteId,
      name: name.length > 120 ? name.substring(0, 120) : name,
      category: category,
      brand: brandName,
      model: device.name,
      iconKey: category.iconKey,
      isFavorite: false,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(remoteRepositoryProvider).upsertRemoteWithKeys(
          RemoteWithKeys(device: remote, keys: keys),
        );
    if (!context.mounted) return;
    Haptics.press();
    showAppSnackBar(
      context,
      'Fernbedienung „${remote.name}“ mit ${keys.length} Tasten gespeichert.',
      action: SnackBarAction(
        label: 'Öffnen',
        onPressed: () => router.push('/remote/$remoteId'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogRepositoryProvider);
    final state = ref.watch(signalFinderProvider);
    final controller = ref.read(signalFinderProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Signal-Finder'),
        actions: <Widget>[
          if (state.brandId != null)
            IconButton(
              tooltip: 'Andere Marke wählen',
              onPressed: () {
                Haptics.tap();
                controller.clearBrand();
              },
              icon: const Icon(Icons.storefront_outlined),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          const IrHardwareBanner(),
          Expanded(
            child: catalog == null
                ? const EmptyState(
                    icon: Icons.storage_outlined,
                    title: 'Gerätedatenbank nicht verfügbar',
                    message:
                        'Die eingebaute Gerätedatenbank konnte nicht geladen werden. Bitte starte die App neu.',
                  )
                : state.brandId == null
                    ? _BrandSelectionView(catalog: catalog)
                    : _TestRemoteView(catalog: catalog),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------
// Markenauswahl
// ---------------------------------------------------------------------

class _BrandSelectionView extends ConsumerStatefulWidget {
  final CatalogRepository catalog;

  const _BrandSelectionView({required this.catalog});

  @override
  ConsumerState<_BrandSelectionView> createState() => _BrandSelectionViewState();
}

class _BrandSelectionViewState extends ConsumerState<_BrandSelectionView> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  // Zuletzt an den Finder-Controller gemeldeter Suchbegriff (fürs Löschen).
  String _appliedSearch = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // Debounce: erst nach 200 ms ruhiger Eingabe filtern, damit nicht bei
  // jedem Zeichen die komplette Markenliste neu abgefragt wird.
  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      _appliedSearch = value;
      ref.read(signalFinderProvider.notifier).setSearch(value);
      if (mounted) setState(() {});
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    _appliedSearch = '';
    ref.read(signalFinderProvider.notifier).setSearch('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(signalFinderProvider);
    final controller = ref.read(signalFinderProvider.notifier);
    final categories = ref.watch(finderCategoriesProvider);
    final brands = ref.watch(finderBrandsProvider);
    final scheme = Theme.of(context).colorScheme;
    final categoryIcon = SignalFinderScreen._categoryIcon(state.category);

    // Gefilterte Liste wird lazy als Sliver gebaut (kein Voll-Layout).
    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(Icons.lightbulb_outline, color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Modell unbekannt? Wähle die Marke und probiere die passenden '
                            'Fernbedienungen aus der Datenbank durch – am besten mit '
                            'Lauter/Leiser oder Stumm, ohne das Gerät auszuschalten.',
                            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownMenu<String?>(
                  key: ValueKey<String>('finder-category-${state.category ?? 'alle'}'),
                  initialSelection: state.category,
                  // Volle Breite wie bisheriges `isExpanded: true`.
                  expandedInsets: EdgeInsets.zero,
                  enableFilter: false,
                  label: const Text('Geräteart'),
                  leadingIcon: const Icon(Icons.category_outlined),
                  dropdownMenuEntries: <DropdownMenuEntry<String?>>[
                    const DropdownMenuEntry<String?>(
                      value: null,
                      label: 'Alle Kategorien',
                    ),
                    for (final category in categories)
                      DropdownMenuEntry<String?>(
                        value: category.slug,
                        label: '${category.label} (${category.deviceCount})',
                        labelWidget: Text(
                          '${category.label} (${category.deviceCount})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onSelected: (value) {
                    Haptics.tap();
                    controller.setCategory(value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    labelText: 'Marke suchen',
                    hintText: 'z. B. Samsung, LG, Sony',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isEmpty && _appliedSearch.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Suche löschen',
                            icon: const Icon(Icons.clear),
                            onPressed: _clearSearch,
                          ),
                  ),
                  onChanged: _onSearchChanged,
                ),
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text(
                    brands.isEmpty
                        ? 'Keine Marke gefunden'
                        : '${brands.length} ${brands.length == 1 ? 'Marke' : 'Marken'}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (brands.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Text(
                'Für diese Auswahl gibt es keine Treffer. Ändere die Geräteart oder den Suchbegriff.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            sliver: SliverList.builder(
              itemCount: brands.length,
              itemBuilder: (context, index) {
                final brand = brands[index];
                final isFirst = index == 0;
                final isLast = index == brands.length - 1;
                return RepaintBoundary(
                  key: ValueKey<String>('finder-brand-${brand.id}'),
                  child: Card(
                    margin: EdgeInsets.only(bottom: isLast ? 0 : 2),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (!isFirst) const Divider(height: 1, indent: 64),
                        ListTile(
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              categoryIcon,
                              size: 20,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                          title: Text(
                            brand.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            brand.deviceCount == 1
                                ? '1 Gerät'
                                : '${brand.deviceCount} Geräte',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Haptics.tap();
                            controller.selectBrand(brand);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------
// Test-Fernbedienung
// ---------------------------------------------------------------------

class _TestRemoteView extends ConsumerStatefulWidget {
  final CatalogRepository catalog;

  const _TestRemoteView({required this.catalog});

  @override
  ConsumerState<_TestRemoteView> createState() => _TestRemoteViewState();
}

class _TestRemoteViewState extends ConsumerState<_TestRemoteView> {
  // Cache der Pflicht-Tasten je Gerät: getFinderButtons() läuft nur beim
  // Gerätewechsel, nicht bei jedem Rebuild (z. B. nach dem Senden).
  int? _cachedDeviceId;
  Map<String, CatalogSignal> _cachedButtons = const <String, CatalogSignal>{};

  Map<String, CatalogSignal> _buttonsFor(int deviceId) {
    if (_cachedDeviceId != deviceId) {
      _cachedDeviceId = deviceId;
      _cachedButtons = widget.catalog.getFinderButtons(deviceId);
    }
    return _cachedButtons;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(signalFinderProvider);
    final controller = ref.read(signalFinderProvider.notifier);
    final devices = ref.watch(finderDevicesProvider);
    final selection = ref.watch(finderCurrentDeviceProvider);
    final scheme = Theme.of(context).colorScheme;

    if (selection == null) {
      return EmptyState(
        icon: Icons.search_off,
        title: 'Keine Geräte gefunden',
        message: 'Für „${state.brandName ?? 'diese Marke'}“ gibt es in dieser '
            'Geräteart keine Einträge.',
        action: OutlinedButton(
          onPressed: () => controller.clearBrand(),
          child: const Text('Andere Marke wählen'),
        ),
      );
    }

    final device = selection.device;
    final buttons = _buttonsFor(device.id);
    final brandName = state.brandName ?? '';

    Future<void> send(String canonical) async {
      final signal = buttons[canonical];
      if (signal == null) return;
      await SignalFinderScreen._send(context, ref, signal);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Zurück zur Markenauswahl',
                      onPressed: () {
                        Haptics.tap();
                        controller.clearBrand();
                      },
                      icon: const Icon(Icons.arrow_back),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            brandName,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            selection.total == 1
                                ? '1 Modell in der Datenbank'
                                : 'Modell ${selection.index + 1} von ${selection.total}',
                            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    if (selection.total > 1) ...<Widget>[
                      IconButton.filledTonal(
                        tooltip: 'Vorheriges Modell',
                        onPressed: () {
                          Haptics.tap();
                          final prev = selection.previous(devices);
                          if (prev != null) controller.selectDevice(prev.device.id);
                        },
                        icon: const Icon(Icons.chevron_left),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        tooltip: 'Nächstes Modell',
                        onPressed: () {
                          Haptics.tap();
                          final next = selection.next(devices);
                          if (next != null) controller.selectDevice(next.device.id);
                        },
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      DropdownMenu<int>(
                        key: ValueKey<String>('finder-device-${device.id}'),
                        initialSelection: device.id,
                        // Volle Breite wie bisheriges `isExpanded: true`.
                        expandedInsets: EdgeInsets.zero,
                        enableFilter: false,
                        label: const Text('Modell'),
                        dropdownMenuEntries: <DropdownMenuEntry<int>>[
                          for (final item in devices)
                            DropdownMenuEntry<int>(
                              value: item.id,
                              label: item.name,
                              labelWidget: Text(
                                item.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onSelected: (value) {
                          if (value == null) return;
                          Haptics.tap();
                          controller.selectDevice(value);
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: selection.total > 1
                                  ? () {
                                      Haptics.tap();
                                      final prev = selection.previous(devices);
                                      if (prev != null) {
                                        controller.selectDevice(prev.device.id);
                                      }
                                    }
                                  : null,
                              icon: const Icon(Icons.chevron_left, size: 18),
                              label: const Text('Vorheriges'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: selection.total > 1
                                  ? () {
                                      Haptics.tap();
                                      final next = selection.next(devices);
                                      if (next != null) {
                                        controller.selectDevice(next.device.id);
                                      }
                                    }
                                  : null,
                              icon: const Icon(Icons.chevron_right, size: 18),
                              label: const Text('Nächstes Modell'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.settings_remote, size: 18, color: scheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Test-Fernbedienung',
                      style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onSurface),
                    ),
                    const Spacer(),
                    Flexible(
                      child: Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _TestRemotePad(
                  hasPower: buttons.containsKey('power'),
                  hasMute: buttons.containsKey('mute'),
                  hasVolUp: buttons.containsKey('vol_up'),
                  hasVolDown: buttons.containsKey('vol_dn'),
                  hasChUp: buttons.containsKey('ch_up'),
                  hasChDown: buttons.containsKey('ch_dn'),
                  hasUp: buttons.containsKey('up'),
                  hasDown: buttons.containsKey('down'),
                  hasLeft: buttons.containsKey('left'),
                  hasRight: buttons.containsKey('right'),
                  hasOk: buttons.containsKey('ok'),
                  onSend: send,
                ),
                const SizedBox(height: 10),
                Text(
                  'Ausgegraute Tasten sind für dieses Modell nicht in der Datenbank hinterlegt.',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => SignalFinderScreen._saveDevice(
            context,
            ref,
            brandName: brandName,
            device: device,
          ),
          icon: const Icon(Icons.save_alt),
          label: const Text('Als Fernbedienung speichern'),
        ),
      ],
    );
  }
}

/// Kompakte Test-Fernbedienung mit allen Pflicht-Tasten.
class _TestRemotePad extends StatelessWidget {
  final bool hasPower;
  final bool hasMute;
  final bool hasVolUp;
  final bool hasVolDown;
  final bool hasChUp;
  final bool hasChDown;
  final bool hasUp;
  final bool hasDown;
  final bool hasLeft;
  final bool hasRight;
  final bool hasOk;
  final void Function(String canonical) onSend;

  const _TestRemotePad({
    required this.hasPower,
    required this.hasMute,
    required this.hasVolUp,
    required this.hasVolDown,
    required this.hasChUp,
    required this.hasChDown,
    required this.hasUp,
    required this.hasDown,
    required this.hasLeft,
    required this.hasRight,
    required this.hasOk,
    required this.onSend,
  });

  Widget _button(
    String canonical, {
    required bool available,
    required String label,
    required String iconKey,
    bool accent = false,
    bool compact = false,
  }) {
    return IrButtonTile(
      label: label,
      iconKey: iconKey,
      accent: accent,
      compact: compact,
      enabled: available,
      onTap: () => onSend(canonical),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        SizedBox(
          height: 62,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _button('power',
                    available: hasPower, label: 'Ein/Aus', iconKey: 'power', accent: true),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _button('mute', available: hasMute, label: 'Stumm', iconKey: 'mute'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final padSize = (constraints.maxWidth * 0.56).clamp(150.0, 240.0);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SizedBox(
                  width: padSize,
                  height: padSize,
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: Row(
                          children: <Widget>[
                            const Expanded(child: SizedBox.shrink()),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _button('up',
                                  available: hasUp, label: 'Hoch', iconKey: 'up', compact: true),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(child: SizedBox.shrink()),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: _button('left',
                                  available: hasLeft, label: 'Links', iconKey: 'left', compact: true),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _button('ok',
                                  available: hasOk, label: 'OK', iconKey: 'ok', compact: true),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _button('right',
                                  available: hasRight, label: 'Rechts', iconKey: 'right', compact: true),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Row(
                          children: <Widget>[
                            const Expanded(child: SizedBox.shrink()),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _button('down',
                                  available: hasDown, label: 'Runter', iconKey: 'down', compact: true),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(child: SizedBox.shrink()),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: padSize,
                    child: Column(
                      children: <Widget>[
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: _button('vol_up',
                                    available: hasVolUp, label: 'Lauter', iconKey: 'vol_up'),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _button('vol_dn',
                                    available: hasVolDown, label: 'Leiser', iconKey: 'vol_dn'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: _button('ch_up',
                                    available: hasChUp, label: 'Sender +', iconKey: 'ch_up'),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: _button('ch_dn',
                                    available: hasChDown, label: 'Sender −', iconKey: 'ch_dn'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}
