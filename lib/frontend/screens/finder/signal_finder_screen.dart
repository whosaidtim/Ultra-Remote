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
import '../../providers/tv_killer_providers.dart';
import '../../utils/feedback.dart';
import '../../utils/haptics.dart';
import '../../widgets/brand_mark.dart';
import '../../widgets/ir_hardware_banner.dart';
import '../../widgets/source_badge.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/ir_button_tile.dart';

/// Signal-Finder: Marke (und optional Modell) wählen und die passenden
/// Fernbedienungen der Datenbank mit den Pflicht-Testtasten durchprobieren.
class SignalFinderScreen extends ConsumerWidget {
  const SignalFinderScreen({super.key});

  // Kategorie-Slug (wie in `CatalogRepository.categoryLabels`, alle
  // 44 Slugs der gebündelten Datenbank) → kleines Material-Symbol für
  // das geschlossene Geräteart-Feld, die Menü-Einträge und die
  // Marken-Zeilen. Unbekannte Slugs fallen auf `category_outlined`
  // zurück, `null` („Alle Kategorien“) nutzt das Apps-Symbol.
  static const Map<String, IconData> _categoryIcons =
      <String, IconData>{
        'TVs': Icons.tv,
        'SoundBars': Icons.speaker,
        'Speakers': Icons.headphones,
        'Projectors': Icons.videocam,
        'Blu-Ray': Icons.album,
        'Streaming_Devices': Icons.live_tv,
        'Audio_and_Video_Receivers': Icons.surround_sound,
        'DVD_Players': Icons.movie,
        'Monitors': Icons.monitor,
        'ACs': Icons.ac_unit,
        'Fans': Icons.wind_power,
        'LED_Lighting': Icons.lightbulb,
        'CD_Players': Icons.music_note,
        'TV_Tuner': Icons.satellite,
        'Universal_TV_Remotes': Icons.settings_remote,
        'Cable_Boxes': Icons.dvr,
        'Air_Purifiers': Icons.air,
        'Bidet': Icons.water_drop,
        'CCTV': Icons.security,
        'Cameras': Icons.photo_camera,
        'Car_Multimedia': Icons.directions_car,
        'Clocks': Icons.access_time,
        'Computers': Icons.computer,
        'Consoles': Icons.sports_esports,
        'Converters': Icons.swap_horiz,
        'DVB-T': Icons.settings_input_antenna,
        'Digital_Signs': Icons.smart_display,
        'Dust_Collectors': Icons.factory,
        'Fireplaces': Icons.fireplace,
        'Head_Units': Icons.radio,
        'Heaters': Icons.whatshot,
        'Humidifiers': Icons.waves,
        'KVM': Icons.keyboard,
        'Laserdisc': Icons.play_circle_outline,
        'Miscellaneous': Icons.category_outlined,
        'Multimedia': Icons.music_video,
        'Picture_Frames': Icons.photo,
        'Toys': Icons.toys,
        'Touchscreen_Displays': Icons.touch_app,
        'VCR': Icons.video_library,
        'Vacuum_Cleaners': Icons.cleaning_services,
        'Videoconferencing': Icons.video_call,
        'Whiteboards': Icons.dashboard,
        'Window_cleaners': Icons.window,
      };

  static IconData _categoryIcon(String? slug) {
    if (slug == null) return Icons.apps;
    return _categoryIcons[slug] ?? Icons.category_outlined;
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

  // Aktueller Sortiermodus der Markenliste (nur lokaler Screen-State, wie
  // im TV-Killer): Die Suche und der Kategorie-Wechsel ändern ihn nicht,
  // ein neuer Modus sortiert nur die bereits gelieferte Markenliste um.
  PopularBrandSortMode _sortMode = PopularBrandSortMode.manufacturer;

  /// Hersteller-Tier einer Marke aus
  /// [popularTvBrandManufacturerTiers]: Die Map ist über den
  /// kleingeschriebenen Markennamen indiziert (so auch die Marken-IDs im
  /// TV-Killer-Katalog), deshalb wird hier der Katalogname kleingeschrieben.
  /// Unbekannte Marken erhalten Tier 99 und landen ans Listenende.
  int _tierFor(CatalogBrand brand) =>
      popularTvBrandManufacturerTiers[brand.name.trim().toLowerCase()] ?? 99;

  /// Sortiert die Markenliste lokal nach [_sortMode] (analog TV-Killer,
  /// dort [sortPopularTvBrands] mit der Power-Code-Anzahl):
  ///
  /// - `manufacturer` (Herstellergröße): Tier aufsteigend, dann Gerätezahl
  ///   absteigend, dann Name A–Z.
  /// - `nameAsc`/`nameDesc`: nach Name auf- bzw. absteigend.
  /// - `countAsc` (Anzahl aufsteigend): nach Gerätezahl aufsteigend,
  ///   Tie-Break bei gleicher Anzahl nach Name A–Z.
  /// - `countDesc` (Anzahl absteigend): nach Gerätezahl absteigend,
  ///   Tie-Break bei gleicher Anzahl nach Tier aufsteigend, dann Name A–Z.
  ///
  /// Die Eingangsliste bleibt unverändert (Kopie).
  List<CatalogBrand> _sortFinderBrands(List<CatalogBrand> brands) {
    int byNameAsc(CatalogBrand a, CatalogBrand b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (byName != 0) return byName;
      return a.id.compareTo(b.id);
    }

    int byNameDesc(CatalogBrand a, CatalogBrand b) {
      final byName = b.name.toLowerCase().compareTo(a.name.toLowerCase());
      if (byName != 0) return byName;
      return a.id.compareTo(b.id);
    }

    final result = List<CatalogBrand>.of(brands);
    result.sort((a, b) {
      if (_sortMode == PopularBrandSortMode.manufacturer) {
        final byTier = _tierFor(a).compareTo(_tierFor(b));
        if (byTier != 0) return byTier;
        final byCount = b.deviceCount.compareTo(a.deviceCount);
        if (byCount != 0) return byCount;
        return byNameAsc(a, b);
      }
      if (_sortMode == PopularBrandSortMode.nameAsc) {
        return byNameAsc(a, b);
      }
      if (_sortMode == PopularBrandSortMode.nameDesc) {
        return byNameDesc(a, b);
      }
      if (_sortMode == PopularBrandSortMode.countAsc) {
        final byCount = a.deviceCount.compareTo(b.deviceCount);
        if (byCount != 0) return byCount;
        return byNameAsc(a, b);
      }
      // countDesc
      final byCount = b.deviceCount.compareTo(a.deviceCount);
      if (byCount != 0) return byCount;
      final byTier = _tierFor(a).compareTo(_tierFor(b));
      if (byTier != 0) return byTier;
      return byNameAsc(a, b);
    });
    return result;
  }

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

  // Kleines Anker-Popup direkt unter dem Info-Symbol (wie beim
  // Intervall im TV-Killer, nur nach unten geöffnet): Die Karte
  // wächst per Fade+Scale aus dem Symbol heraus und schließt beim
  // Tippen außerhalb (Barrier). Ersetzt die frühere große
  // Erklärungs-Card; der Text ist derselbe Hinweistext, ohne
  // zusätzliche Überschrift.
  void _showFinderInfo(BuildContext anchorContext) {
    final box = anchorContext.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final anchorRect = box.localToGlobal(Offset.zero) & box.size;
    final screenSize = MediaQuery.sizeOf(anchorContext);
    final scheme = Theme.of(anchorContext).colorScheme;
    final cardWidth = screenSize.width - 24 < 280
        ? screenSize.width - 24
        : 280.0;
    var left = anchorRect.right - cardWidth;
    if (left < 12) left = 12;
    final maxLeft = screenSize.width - 12 - cardWidth;
    if (left > maxLeft) left = maxLeft;
    final top = anchorRect.bottom + 8;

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
              top: top,
              width: cardWidth,
              child: Material(
                elevation: 6,
                color: scheme.primaryContainer,
                shadowColor: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Text(
                    'Modell unbekannt? Wähle die Marke und probiere '
                    'die passenden Fernbedienungen aus der Datenbank '
                    'durch – am besten mit Lauter/Leiser oder Stumm, '
                    'ohne das Gerät auszuschalten.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: scheme.onPrimaryContainer,
                    ),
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
              alignment: Alignment.topRight,
              scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
              child: child,
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(signalFinderProvider);
    final controller = ref.read(signalFinderProvider.notifier);
    final categories = ref.watch(finderCategoriesProvider);
    // Die vom Provider gelieferte (gefilterte) Markenliste wird nur lokal
    // nach dem gewählten Modus sortiert; Suche/Kategorie bleiben unberührt.
    final brands = _sortFinderBrands(ref.watch(finderBrandsProvider));
    final scheme = Theme.of(context).colorScheme;
    final categoryIcon = SignalFinderScreen._categoryIcon(state.category);

    // Anzeige im geschlossenen Geräteart-Feld: Der Provider-Default
    // (`category == null`) zeigt „Alle Kategorien“, eine gewählte Kategorie
    // „Label (Anzahl)“ aus der von `getCategories()` gelieferten Reihenfolge.
    // Der Screen erzwingt keine eigene Kategorie.
    var selectedCategoryLabel = state.category ?? 'Alle Kategorien';
    if (state.category != null) {
      for (final category in categories) {
        if (category.slug == state.category) {
          selectedCategoryLabel =
              '${category.label} (${category.deviceCount})';
          break;
        }
      }
    }

    // Kompaktes Geräteart-Feld (44 dp hoch, einzeilig): ein als Feld
    // gestylter `OutlinedButton` mit `MenuAnchor`. Das Label „Geräteart“
    // steht klein als Prefix im Feld, rechts die Auswahl mit Zähler und
    // der Pfeil. Das Menü folgt der `getCategories()`-Reihenfolge
    // („Alle Kategorien“ zuerst, dann die Kategorien wie geliefert).
    // Die Menühöhe ist auf 60 % der Screenhöhe gedeckelt (das Panel
    // scrollt intern), die Breite auf 320 dp; die Einträge sind nur
    // 42 dp hoch statt der üblichen 48 dp.
    final menuMaxHeight = MediaQuery.sizeOf(context).height * 0.6;

    Widget categoryMenuItem({
      required IconData icon,
      required String label,
      required bool selected,
      required VoidCallback onPressed,
    }) {
      return MenuItemButton(
        onPressed: onPressed,
        style: MenuItemButton.styleFrom(
          minimumSize: const Size(0, 42),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.centerLeft,
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14),
              ),
            ),
            const SizedBox(width: 8),
            // Reservierter Platz rechts, damit alle Labels bündig
            // beginnen; das Häkchen erscheint nur bei der Auswahl.
            SizedBox(
              width: 18,
              child: selected
                  ? Icon(Icons.check, size: 18, color: scheme.primary)
                  : null,
            ),
          ],
        ),
      );
    }

    final categoryField = MenuAnchor(
      style: MenuStyle(
        alignment: AlignmentDirectional.bottomStart,
        minimumSize: const WidgetStatePropertyAll<Size?>(Size(240, 0)),
        maximumSize: WidgetStatePropertyAll<Size?>(
          Size(320, menuMaxHeight),
        ),
      ),
      crossAxisUnconstrained: false,
      builder: (context, menuController, child) {
        return Tooltip(
          message: 'Geräteart wählen',
          child: OutlinedButton(
            onPressed: () {
              if (menuController.isOpen) {
                menuController.close();
              } else {
                menuController.open();
              }
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.centerLeft,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              side: BorderSide(color: scheme.outlineVariant),
              foregroundColor: scheme.onSurface,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      menuChildren: <Widget>[
        categoryMenuItem(
          icon: SignalFinderScreen._categoryIcon(null),
          label: 'Alle Kategorien',
          selected: state.category == null,
          onPressed: () {
            Haptics.tap();
            controller.setCategory(null);
          },
        ),
        for (final category in categories)
          categoryMenuItem(
            icon: SignalFinderScreen._categoryIcon(category.slug),
            label: '${category.label} (${category.deviceCount})',
            selected: state.category == category.slug,
            onPressed: () {
              Haptics.tap();
              controller.setCategory(category.slug);
            },
          ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.max,
        children: <Widget>[
          Icon(categoryIcon, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Text(
            'Geräteart:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              selectedCategoryLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
          ),
          const SizedBox(width: 4),
          Icon(
            Icons.arrow_drop_down,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );

    // Kompakter Sortier-Button über der Markenliste (analog TV-Killer):
    // `MenuAnchor` mit Sortier-Icon und aktuellem Modus-Label.
    final sortButton = Flexible(
      child: MenuAnchor(
        style: const MenuStyle(
          alignment: AlignmentDirectional.bottomEnd,
          maximumSize: WidgetStatePropertyAll<Size?>(
            Size(280, double.infinity),
          ),
        ),
        crossAxisUnconstrained: false,
        builder: (context, menuController, child) {
          return Tooltip(
            message: 'Markensortierung',
            child: TextButton(
              onPressed: () {
                if (menuController.isOpen) {
                  menuController.close();
                } else {
                  menuController.open();
                }
              },
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: scheme.onSurfaceVariant,
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
        menuChildren: <Widget>[
          for (final mode in PopularBrandSortMode.values)
            MenuItemButton(
              onPressed: () {
                Haptics.tap();
                setState(() => _sortMode = mode);
              },
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 18,
                    child: mode == _sortMode
                        ? Icon(Icons.check, size: 18, color: scheme.primary)
                        : null,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      mode.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.sort, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  _sortMode.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Gefilterte Liste wird lazy als Sliver gebaut (kein Voll-Layout).
    return CustomScrollView(
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                categoryField,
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
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          brands.isEmpty
                              ? 'Keine Marke gefunden'
                              : '${brands.length} ${brands.length == 1 ? 'Marke' : 'Marken'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Schlankes Info-Symbol statt der früheren
                      // großen Erklärungs-Card: ein Anker-Popup
                      // unterhalb des Symbols zeigt denselben Text.
                      Builder(
                        builder: (buttonContext) => IconButton(
                          tooltip: 'Hilfe zum Signal-Finder',
                          icon: const Icon(Icons.info_outline, size: 19),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showFinderInfo(buttonContext),
                        ),
                      ),
                      const SizedBox(width: 2),
                      sortButton,
                    ],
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
                // Eine große zusammenhängende Karte statt Einzel-
                // karten: nahtlose Zeilen mit Trennlinien, nur die
                // oberste Zeile oben und die unterste unten
                // abgerundet (Umriss aus Segmenten zusammengesetzt).
                final groupRadius = BorderRadius.only(
                  topLeft: Radius.circular(isFirst ? 20 : 0),
                  topRight: Radius.circular(isFirst ? 20 : 0),
                  bottomLeft: Radius.circular(isLast ? 20 : 0),
                  bottomRight: Radius.circular(isLast ? 20 : 0),
                );
                final groupBorderSide = BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.6),
                );
                // Kompakte zweizeilige Zeile (~56 dp): Icon-Box
                // (36 dp) mit dem Kategorie-Symbol der aktuellen
                // Geräteart, Markenname fett in Zeile 1 und die
                // Gerätezahl als eigene zweite Zeile darunter.
                // Beide Texte kürzen mit Ellipsis, damit lange Namen
                // (auch in der Ahem-Testschrift) nicht überlaufen.
                return RepaintBoundary(
                  key: ValueKey<String>('finder-brand-${brand.id}'),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: groupRadius,
                      border: Border(
                        top: isFirst ? groupBorderSide : BorderSide.none,
                        bottom: isLast ? groupBorderSide : BorderSide.none,
                        left: groupBorderSide,
                        right: groupBorderSide,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        InkWell(
                          customBorder: RoundedRectangleBorder(
                            borderRadius: groupRadius,
                          ),
                          onTap: () {
                            Haptics.tap();
                            controller.selectBrand(brand);
                          },
                          child: ListTile(
                            minTileHeight: 56,
                            minVerticalPadding: 8,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            leading: BrandMark(brandName: brand.name),
                            title: Text(
                              brand.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              brand.deviceCount == 1
                                  ? '1 Gerät'
                                  : '${brand.deviceCount} Geräte',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (!isLast)
                          Divider(
                            height: 1,
                            indent: 60,
                            endIndent: 16,
                            color: scheme.outlineVariant.withValues(
                              alpha: 0.5,
                            ),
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

    // Geräte-Auswahl als Bottom-Sheet statt Dropdown-Menü:
    // Die Höhe folgt der Anzahl (wenige Geräte = kleines
    // Blatt) und ist auf drei Viertel der Bildschirmhöhe
    // begrenzt – immer unterhalb der Statusleiste
    // (SafeArea); bei vielen Geräten scrollt die Liste und
    // startet an der aktuell gewählten Position.
    Future<void> openDevicePicker() async {
      final selectedIndex = devices.indexWhere(
        (item) => item.id == device.id,
      );
      final sheetScrollController = ScrollController(
        initialScrollOffset: ((selectedIndex * 56 - 112)
                .clamp(0, devices.length * 56))
            .toDouble(),
      );
      final mediaQuery = MediaQuery.of(context);
      var maxSheetHeight = mediaQuery.size.height * 0.75;
      final safeMaxHeight =
          mediaQuery.size.height - mediaQuery.padding.top - 16;
      if (safeMaxHeight < maxSheetHeight) maxSheetHeight = safeMaxHeight;
      try {
        final selectedId = await showModalBottomSheet<int>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          constraints: BoxConstraints(maxHeight: maxSheetHeight),
          builder: (sheetContext) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                  child: Text(
                    'Modell wählen',
                    style: Theme.of(sheetContext).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    controller: sheetScrollController,
                    itemCount: devices.length,
                    itemExtent: 56,
                    itemBuilder: (context, index) {
                      final item = devices[index];
                      final selected = item.id == device.id;
                      return ListTile(
                        key: ValueKey<String>(
                          'finder-device-option-${item.id}',
                        ),
                        minTileHeight: 56,
                        selected: selected,
                        leading: SizedBox(
                          width: 24,
                          child: selected
                              ? Icon(Icons.check, color: scheme.primary)
                              : null,
                        ),
                        title: Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: selected
                              ? const TextStyle(fontWeight: FontWeight.w700)
                              : null,
                        ),
                        trailing: item.sourceLabel.trim().isNotEmpty
                            ? SourceBadge(label: item.sourceLabel)
                            : null,
                        onTap: () =>
                            Navigator.of(sheetContext).pop(item.id),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
        if (selectedId == null) return;
        Haptics.tap();
        controller.selectDevice(selectedId);
      } finally {
        sheetScrollController.dispose();
      }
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
                          // Untertitel-Zeile des Geräte-Kopfs: Die
                          // Modell-Angabe links kürzt bei Bedarf mit
                          // Ellipsis, das Quellen-Badge des gewählten
                          // Geräts sitzt rechts daneben (nie in den
                          // quellenübergreifend gemergten Marken-Zeilen).
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  selection.total == 1
                                      ? '1 Modell in der Datenbank'
                                      : 'Modell ${selection.index + 1} von ${selection.total}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                                ),
                              ),
                              if (device.sourceLabel.trim().isNotEmpty) ...<Widget>[
                                const SizedBox(width: 8),
                                SourceBadge(label: device.sourceLabel),
                              ],
                            ],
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
                      InkWell(
                        key: const ValueKey<String>('finder-device-field'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: openDevicePicker,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Modell',
                            border: OutlineInputBorder(),
                            suffixIcon: Icon(Icons.arrow_drop_down),
                          ),
                          child: Text(
                            device.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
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
