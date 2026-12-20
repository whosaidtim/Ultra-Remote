import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/catalog/catalog_repository.dart';
import '../../backend/models/catalog_models.dart';
import '../../backend/models/remote_device.dart';
import '../../backend/repositories/remote_repository.dart';
import '../../backend/util/button_naming.dart';
import '../providers/app_providers.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';
import 'key_selection_dialog.dart';
import 'remote_actions.dart';

/// Quelle einer neuen Fernbedienung im Auswahl-Blatt.
enum _RemoteSource {
  /// Leere Fernbedienung über den bestehenden Flow anlegen.
  createNew,

  /// Komplette Fernbedienung aus den eigenen Fernbedienungen kopieren.
  ownRemote,

  /// Komplette Fernbedienung aus der Gerätedatenbank übernehmen.
  database,
}

/// Zeigt das Auswahl-Blatt „Fernbedienung hinzufügen“ und führt die
/// gewählte Quelle aus: „Neu erstellen“ über den bestehenden
/// [createRemoteFlow], „Aus eigener Fernbedienung“ als Kopie mit
/// Tasten-Auswahl und „Aus Datenbank“ über Marke → Gerät mit
/// Tasten-Auswahl. Abbruch lässt alles unverändert.
///
/// Das Erstellen spiegelt das Post-Verhalten von [createRemoteFlow]:
/// Nach dem Anlegen wird die neue Fernbedienung geöffnet. [ref] wird
/// verwendet, um das Fernbedienungs-Repository und den Gerätekatalog zu
/// laden.
Future<void> showAddRemoteSourceFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final source = await showModalBottomSheet<_RemoteSource>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      return SafeArea(
        // Scrollbar gegen Überlauf bei kleiner Höhe/großer Schrift.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
            ListTile(
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.settings_remote,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              title: const Text(
                'Fernbedienung hinzufügen',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Neu erstellen oder eine vorhandene Fernbedienung übernehmen',
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('Neu erstellen'),
              subtitle: const Text(
                'Leere Fernbedienung mit Namen und Kategorie anlegen',
              ),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_RemoteSource.createNew),
            ),
            ListTile(
              leading: const Icon(Icons.settings_remote),
              title: const Text('Aus eigener Fernbedienung'),
              subtitle: const Text(
                'Tasten einer vorhandenen Fernbedienung übernehmen',
              ),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_RemoteSource.ownRemote),
            ),
            ListTile(
              leading: const Icon(Icons.storage_outlined),
              title: const Text('Aus Datenbank'),
              subtitle: const Text('Gerät aus der Gerätedatenbank übernehmen'),
              onTap: () =>
                  Navigator.of(sheetContext).pop(_RemoteSource.database),
            ),
            const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
  if (source == null || !context.mounted) return;
  switch (source) {
    case _RemoteSource.createNew:
      await createRemoteFlow(context, ref);
    case _RemoteSource.ownRemote:
      await _showOwnRemoteCopyFlow(context, ref);
    case _RemoteSource.database:
      await _showDatabaseRemoteFlow(context, ref);
  }
}

/// Legt die neue Fernbedienung an, zeigt die Bestätigungs-Snackbar und
/// öffnet sie anschließend – wie [createRemoteFlow] nach dem Erstellen.
void _openCreatedRemote(
  BuildContext context,
  RemoteDevice created,
  int keyCount,
) {
  showAppSnackBar(
    context,
    'Fernbedienung „${created.name}“ mit $keyCount '
    '${keyCount == 1 ? 'Taste' : 'Tasten'} hinzugefügt.',
  );
  context.push('/remote/${created.id}');
}

// -------------------------------------------------------------------------
// 3a: Aus eigener Fernbedienung kopieren
// -------------------------------------------------------------------------

/// Ablauf „Aus eigener Fernbedienung“: Quelle wählen, Tasten auswählen
/// und als neue Fernbedienung mit dem Namenszusatz „(Kopie)“ anlegen.
/// Layout, Farbe und Form jeder gewählten Taste (inklusive Freiform)
/// werden von der Quelle übernommen; Raum und Favoriten-Status starten
/// frisch (Startbildschirm, nicht angeheftet).
Future<void> _showOwnRemoteCopyFlow(BuildContext context, WidgetRef ref) async {
  final source = await showDialog<RemoteWithKeys>(
    context: context,
    builder: (context) => _OwnRemoteSelectionDialog(
      remoteRepository: ref.read(remoteRepositoryProvider),
    ),
  );
  if (source == null || !context.mounted) return;
  if (source.keys.isEmpty) {
    showAppSnackBar(
      context,
      'Diese Fernbedienung enthält keine Tasten, die übernommen werden '
      'können.',
      error: true,
    );
    return;
  }

  final selected = await showKeySelectionDialog(
    context,
    ref,
    title: source.device.name,
    keys: <SelectableKeySource>[
      for (final key in source.keys)
        SelectableKeySource(
          label: key.label,
          iconKey: key.iconKey,
          code: key.code,
          sourceKey: key,
        ),
    ],
  );
  if (selected == null || selected.isEmpty || !context.mounted) return;

  final repository = ref.read(remoteRepositoryProvider);
  final sourceDevice = source.device;
  try {
    final created = await repository.createRemote(
      name: _copyName(sourceDevice.name),
      category: sourceDevice.category,
      brand: sourceDevice.brand,
      model: sourceDevice.model,
      iconKey: sourceDevice.iconKey,
      roomId: null,
      isFavorite: false,
      gridColumns: sourceDevice.gridColumns,
      keySpacing: sourceDevice.keySpacing,
    );
    for (final selectedKey in selected) {
      final sourceKey = selectedKey.sourceKey;
      final createdKey = await repository.addKey(
        remoteId: created.id,
        label: selectedKey.label,
        iconKey: selectedKey.iconKey,
        code: selectedKey.code,
        gridRow: sourceKey?.gridRow,
        gridColumn: sourceKey?.gridColumn,
        colSpan: sourceKey?.colSpan,
        rowSpan: sourceKey?.rowSpan,
        colorValue: sourceKey?.colorValue,
        buttonShape: sourceKey?.buttonShape ?? 'rounded',
        showLabel: sourceKey?.showLabel ?? true,
      );
      if (sourceKey != null && sourceKey.hasFreeformLayout) {
        await repository.updateKeyFreeformLayout(
          createdKey.id,
          freeX: sourceKey.freeX,
          freeY: sourceKey.freeY,
          freeW: sourceKey.freeW,
          freeH: sourceKey.freeH,
        );
      }
    }
    if (!context.mounted) return;
    _openCreatedRemote(context, created, selected.length);
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Fernbedienung konnte nicht hinzugefügt werden.',
        error: true,
      );
    }
  }
}

/// Name für eine Kopie: Quellname mit dem Zusatz „(Kopie)“, auf
/// höchstens 120 Zeichen gekürzt (der Zusatz bleibt erhalten).
String _copyName(String sourceName) {
  const suffix = ' (Kopie)';
  final trimmed = sourceName.trim();
  final maxSourceLength = 120 - suffix.length;
  final shortened = trimmed.length > maxSourceLength
      ? trimmed.substring(0, maxSourceLength).trimRight()
      : trimmed;
  return '$shortened$suffix';
}

/// Auswahl-Dialog für die eigenen Fernbedienungen (Suchfeld ohne
/// Auto-Fokus, Filter nach Name, Zeilen mit Icon, Name und Tastenzahl).
/// Liefert die gewählte Fernbedienung samt Tasten oder `null`.
class _OwnRemoteSelectionDialog extends StatefulWidget {
  final RemoteRepository remoteRepository;

  const _OwnRemoteSelectionDialog({required this.remoteRepository});

  @override
  State<_OwnRemoteSelectionDialog> createState() =>
      _OwnRemoteSelectionDialogState();
}

class _OwnRemoteSelectionDialogState extends State<_OwnRemoteSelectionDialog> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<RemoteWithKeys>> _remotesFuture;

  @override
  void initState() {
    super.initState();
    _remotesFuture = widget.remoteRepository.getAllRemotesWithKeys();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    Haptics.tap();
    _searchController.clear();
    setState(() {});
  }

  String get _query => _searchController.text.trim().toLowerCase();

  @override
  Widget build(BuildContext context) {
    // Feste Listenhöhe als Klemmung der Bildschirmhöhe (Muster aus dem
    // Tasten-Quellenauswahl-Dialog): KEIN Flexible/shrinkWrap in der
    // Dialogspalte – `scrollable: true` fängt Reste als Scrollen ab.
    final listHeight = (MediaQuery.sizeOf(context).height - 460)
        .clamp(160.0, 360.0)
        .toDouble();

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.settings_remote),
      title: const Text('Aus eigener Fernbedienung'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: _searchController,
              // Bewusst KEIN Auto-Fokus: Die Tastatur soll sich erst
              // öffnen, wenn der Nutzer das Suchfeld selbst antippt.
              autofocus: false,
              decoration: InputDecoration(
                labelText: 'Fernbedienung suchen',
                hintText: 'Name der Fernbedienung',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Suche löschen',
                        icon: const Icon(Icons.clear),
                        onPressed: _clearSearch,
                      ),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            SizedBox(height: listHeight, child: _buildRemoteList()),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }

  Widget _buildRemoteList() {
    return FutureBuilder<List<RemoteWithKeys>>(
      future: _remotesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const _LoadingHint();
        }
        if (snapshot.hasError) {
          return const _Placeholder(
            icon: Icons.error_outline,
            text: 'Die Fernbedienungen konnten nicht geladen werden.',
          );
        }
        final remotes = snapshot.data ?? const <RemoteWithKeys>[];
        if (remotes.isEmpty) {
          return const _Placeholder(
            icon: Icons.settings_remote,
            text:
                'Noch keine Fernbedienungen vorhanden. Lege zuerst eine '
                'Fernbedienung an, um sie zu kopieren.',
          );
        }
        final query = _query;
        final filtered = <RemoteWithKeys>[
          for (final remote in remotes)
            if (query.isEmpty ||
                remote.device.name.toLowerCase().contains(query))
              remote,
        ];
        if (filtered.isEmpty) {
          return const _Placeholder(
            icon: Icons.search_off,
            text: 'Keine Fernbedienung mit diesem Namen gefunden.',
          );
        }
        return ListView.builder(
          itemCount: filtered.length,
          itemBuilder: (context, index) {
            final remote = filtered[index];
            final device = remote.device;
            final count = remote.keys.length;
            return ListTile(
              leading: _IconPreviewBox(
                icon: IconCatalog.deviceIcon(device.iconKey),
              ),
              title: Text(
                device.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${device.category.label} · '
                '${count == 1 ? '1 Taste' : '$count Tasten'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.chevron_right,
                size: 20,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              onTap: () {
                Haptics.tap();
                Navigator.of(context).pop(remote);
              },
            );
          },
        );
      },
    );
  }
}

// -------------------------------------------------------------------------
// 3b: Aus der Gerätedatenbank übernehmen
// -------------------------------------------------------------------------

/// Gewähltes Datenbank-Gerät samt seiner Marke (die Marke steht nicht am
/// Katalog-Gerät selbst, wird aber für die Metadaten der neuen
/// Fernbedienung gebraucht).
class _DatabaseDeviceChoice {
  final CatalogBrand brand;
  final CatalogDevice device;

  const _DatabaseDeviceChoice({required this.brand, required this.device});
}

/// Ablauf „Aus Datenbank“: Marke wählen, Gerät wählen, danach alle
/// Signale des Geräts im Tasten-Auswahl-Dialog bestätigen (inklusive
/// Test-Senden je Signal) und die Fernbedienung mit den Metadaten des
/// Katalog-Geräts anlegen.
Future<void> _showDatabaseRemoteFlow(
  BuildContext context,
  WidgetRef ref,
) async {
  final catalog = ref.read(catalogRepositoryProvider);
  if (catalog == null) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Gerätedatenbank ist nicht verfügbar.',
        error: true,
      );
    }
    return;
  }

  final choice = await showDialog<_DatabaseDeviceChoice>(
    context: context,
    builder: (context) =>
        _DatabaseDeviceSelectionDialog(catalogRepository: catalog),
  );
  if (choice == null || !context.mounted) return;

  final List<CatalogSignal> signals;
  try {
    signals = await Future<List<CatalogSignal>>.microtask(
      () => catalog.getSignals(choice.device.id),
    );
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Signale konnten nicht geladen werden.',
        error: true,
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (signals.isEmpty) {
    showAppSnackBar(
      context,
      'Für dieses Gerät gibt es keine Signale in der Datenbank.',
      error: true,
    );
    return;
  }

  final selected = await showKeySelectionDialog(
    context,
    ref,
    title: _catalogRemoteName(choice.brand.name, choice.device),
    keys: <SelectableKeySource>[
      for (final signal in signals) _keySourceFromSignal(signal),
    ],
  );
  if (selected == null || selected.isEmpty || !context.mounted) return;

  final repository = ref.read(remoteRepositoryProvider);
  final device = choice.device;
  final category = _categoryForCatalogDevice(device);
  final brandName = choice.brand.name.trim();
  try {
    final created = await repository.createRemote(
      name: _catalogRemoteName(choice.brand.name, device),
      category: category,
      brand: brandName.isEmpty ? null : brandName,
      model: device.name,
      iconKey: category.iconKey,
    );
    for (final selectedKey in selected) {
      await repository.addKey(
        remoteId: created.id,
        label: selectedKey.label,
        iconKey: selectedKey.iconKey,
        code: selectedKey.code,
      );
    }
    if (!context.mounted) return;
    _openCreatedRemote(context, created, selected.length);
  } on ArgumentError catch (error) {
    if (context.mounted) {
      showAppSnackBar(context, '${error.message}', error: true);
    }
  } catch (_) {
    if (context.mounted) {
      showAppSnackBar(
        context,
        'Die Fernbedienung konnte nicht hinzugefügt werden.',
        error: true,
      );
    }
  }
}

/// Tasten-Quelle für ein Katalog-Signal: Bezeichnung und Symbol aus der
/// deutschen Tastennamen-Zuordnung, das Signal selbst unverändert.
SelectableKeySource _keySourceFromSignal(CatalogSignal signal) {
  final naming = ButtonNaming.describe(signal.name);
  return SelectableKeySource(
    label: naming.label,
    iconKey: naming.iconKey,
    code: signal.code,
  );
}

/// Name der neuen Fernbedienung aus Marke und Katalog-Gerät: Das Gerät
/// heißt im Katalog meist schon „Marke Modell“ – dann wird die Marke
/// nicht doppelt vorangestellt (wie im Signal-Finder). Auf 120 Zeichen
/// gekürzt.
String _catalogRemoteName(String brandName, CatalogDevice device) {
  final brand = brandName.trim();
  final name = device.name.trim();
  final full =
      brand.isEmpty || name.toLowerCase().startsWith(brand.toLowerCase())
      ? name
      : '$brand $name';
  return full.length > 120 ? full.substring(0, 120).trimRight() : full;
}

/// Kategorie der neuen Fernbedienung zur Katalog-Kategorie (Slug der
/// Datenbank, z. B. `TVs`): Die bekannten Slugs werden direkt zugeordnet
/// (wie im Signal-Finder), alles Übrige läuft über
/// [DeviceCategory.fromId] – unbekannte Kennungen fallen dort auf
/// `other` („Sonstiges“) zurück.
DeviceCategory _categoryForCatalogDevice(CatalogDevice device) {
  switch (device.category) {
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
      return DeviceCategory.fromId(device.category);
  }
}

/// Auswahl-Dialog für ein Gerät aus der Gerätedatenbank: Ablauf wie der
/// Datenbank-Bereich im Tasten-Quellenauswahl-Dialog (Marken einmalig
/// laden, lokale Suche mit ~300-ms-Debounce, Marke → Geräte), endet aber
/// auf der Geräte-Ebene – die Signale werden erst danach im
/// Tasten-Auswahl-Dialog bestätigt.
class _DatabaseDeviceSelectionDialog extends StatefulWidget {
  final CatalogRepository catalogRepository;

  const _DatabaseDeviceSelectionDialog({required this.catalogRepository});

  @override
  State<_DatabaseDeviceSelectionDialog> createState() =>
      _DatabaseDeviceSelectionDialogState();
}

class _DatabaseDeviceSelectionDialogState
    extends State<_DatabaseDeviceSelectionDialog> {
  final TextEditingController _brandSearchController = TextEditingController();
  Timer? _brandSearchDebounce;

  // Angewandter Suchbegriff (erst nach dem Debounce gesetzt).
  String _brandQuery = '';

  List<CatalogBrand>? _brands;
  bool _brandsLoading = false;
  String? _brandsError;

  CatalogBrand? _selectedBrand;
  List<CatalogDevice>? _devices;
  bool _devicesLoading = false;
  String? _devicesError;

  @override
  void initState() {
    super.initState();
    _brandsLoading = true;
    unawaited(_loadBrands());
  }

  @override
  void dispose() {
    _brandSearchDebounce?.cancel();
    _brandSearchController.dispose();
    super.dispose();
  }

  /// Lädt alle Marken einmalig (ohne Kategorie); die Suche filtert
  /// danach lokal auf dieser Liste.
  Future<void> _loadBrands() async {
    final catalog = widget.catalogRepository;
    try {
      final brands = await Future<List<CatalogBrand>>.microtask(
        () => catalog.getBrands(),
      );
      if (!mounted) return;
      setState(() {
        _brands = brands;
        _brandsLoading = false;
        _brandsError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _brandsLoading = false;
        _brandsError = 'Die Marken konnten nicht geladen werden.';
      });
    }
  }

  /// Lädt die Geräte der gewählten Marke.
  Future<void> _loadDevices(CatalogBrand brand) async {
    final catalog = widget.catalogRepository;
    setState(() {
      _selectedBrand = brand;
      _devices = null;
      _devicesLoading = true;
      _devicesError = null;
    });
    try {
      final devices = await Future<List<CatalogDevice>>.microtask(
        () => catalog.getDevices(brandId: brand.id),
      );
      if (!mounted) return;
      // Der Nutzer ist inzwischen zurück zu den Marken gegangen – dann
      // das Ergebnis verwerfen.
      if (_selectedBrand?.id != brand.id) return;
      setState(() {
        _devices = devices;
        _devicesLoading = false;
        _devicesError = null;
      });
    } catch (_) {
      if (!mounted) return;
      if (_selectedBrand?.id != brand.id) return;
      setState(() {
        _devicesLoading = false;
        _devicesError = 'Die Geräte konnten nicht geladen werden.';
      });
    }
  }

  /// Zurück zur Markenliste (wirft die Geräteauswahl weg).
  void _backToBrands() {
    Haptics.tap();
    setState(() {
      _selectedBrand = null;
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
    });
  }

  void _onBrandSearchChanged(String value) {
    // Sofortiger Rebuild, damit das Löschen-Symbol (X) erscheint;
    // gefiltert wird erst nach dem Debounce.
    setState(() {});
    _brandSearchDebounce?.cancel();
    _brandSearchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      setState(() => _brandQuery = value);
    });
  }

  void _clearBrandSearch() {
    Haptics.tap();
    _brandSearchDebounce?.cancel();
    _brandSearchController.clear();
    setState(() => _brandQuery = '');
  }

  List<CatalogBrand> get _filteredBrands {
    final brands = _brands ?? const <CatalogBrand>[];
    final query = _brandQuery.trim().toLowerCase();
    if (query.isEmpty) return brands;
    return <CatalogBrand>[
      for (final brand in brands)
        if (brand.name.toLowerCase().contains(query)) brand,
    ];
  }

  void _pickDevice(CatalogBrand brand, CatalogDevice device) {
    Haptics.tap();
    Navigator.of(context)
        .pop(_DatabaseDeviceChoice(brand: brand, device: device));
  }

  @override
  Widget build(BuildContext context) {
    // Feste Listenhöhe als Klemmung der Bildschirmhöhe (wie im
    // Tasten-Quellenauswahl-Dialog): KEIN Flexible/shrinkWrap in der
    // Dialogspalte – `scrollable: true` fängt Reste als Scrollen ab.
    final listHeight = (MediaQuery.sizeOf(context).height - 460)
        .clamp(160.0, 360.0)
        .toDouble();
    final brand = _selectedBrand;

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.storage_outlined),
      title: const Text('Aus Datenbank'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (brand == null)
              _buildBrandsStep(listHeight)
            else
              _buildDevicesStep(listHeight, brand),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
      ],
    );
  }

  /// Schritt 1: Markensuche und Markenliste.
  Widget _buildBrandsStep(double listHeight) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextField(
          controller: _brandSearchController,
          // Bewusst KEIN Auto-Fokus: Die Tastatur soll sich erst öffnen,
          // wenn der Nutzer das Suchfeld selbst antippt.
          autofocus: false,
          decoration: InputDecoration(
            labelText: 'Marke suchen',
            hintText: 'z. B. Samsung, LG, Sony',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _brandSearchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Suche löschen',
                    icon: const Icon(Icons.clear),
                    onPressed: _clearBrandSearch,
                  ),
          ),
          onChanged: _onBrandSearchChanged,
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildBrandList()),
      ],
    );
  }

  Widget _buildBrandList() {
    if (_brandsLoading && _brands == null) {
      return const _LoadingHint();
    }
    if (_brandsError != null && _brands == null) {
      return _Placeholder(
        icon: Icons.error_outline,
        text: _brandsError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            setState(() {
              _brandsLoading = true;
              _brandsError = null;
            });
            unawaited(_loadBrands());
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final brands = _filteredBrands;
    if (brands.isEmpty) {
      return _Placeholder(
        icon: Icons.search_off,
        text: _brandQuery.trim().isEmpty
            ? 'Keine Marken in der Datenbank gefunden.'
            : 'Keine Marke mit diesem Namen gefunden.',
      );
    }
    return ListView.builder(
      itemCount: brands.length,
      itemBuilder: (context, index) {
        final brand = brands[index];
        return ListTile(
          leading: const _IconPreviewBox(icon: Icons.sell_outlined),
          title: Text(
            brand.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            brand.deviceCount == 1 ? '1 Gerät' : '${brand.deviceCount} Geräte',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadDevices(brand));
          },
        );
      },
    );
  }

  /// Schritt 2: Geräte der gewählten Marke.
  Widget _buildDevicesStep(double listHeight, CatalogBrand brand) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Zurück',
              onPressed: _backToBrands,
              icon: const Icon(Icons.arrow_back),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    brand.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Gerät auswählen',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildDeviceList(brand)),
      ],
    );
  }

  Widget _buildDeviceList(CatalogBrand brand) {
    if (_devicesLoading && _devices == null) {
      return const _LoadingHint();
    }
    if (_devicesError != null && _devices == null) {
      return _Placeholder(
        icon: Icons.error_outline,
        text: _devicesError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            unawaited(_loadDevices(brand));
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final devices = _devices ?? const <CatalogDevice>[];
    if (devices.isEmpty) {
      return const _Placeholder(
        icon: Icons.search_off,
        text: 'Für diese Marke gibt es keine Geräte in der Datenbank.',
      );
    }
    return ListView.builder(
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        return ListTile(
          leading: const _IconPreviewBox(icon: Icons.settings_remote),
          title: Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            CatalogRepository.labelForCategory(device.category),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onTap: () => _pickDevice(brand, device),
        );
      },
    );
  }
}

// -------------------------------------------------------------------------
// Gemeinsame Bausteine der Auswahl-Dialoge oben
// -------------------------------------------------------------------------

/// Kleine Icon-Vorschau in einer 36-dp-Box.
class _IconPreviewBox extends StatelessWidget {
  final IconData icon;

  const _IconPreviewBox({required this.icon});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: scheme.onSecondaryContainer),
    );
  }
}

/// Ladezustand mit kleinem Spinner.
class _LoadingHint extends StatelessWidget {
  const _LoadingHint();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }
}

/// Zentrierter Leer-/Fehlerzustand mit Icon, Text und optionaler Aktion.
class _Placeholder extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Placeholder({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 36, color: scheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...<Widget>[const SizedBox(height: 8), action!],
          ],
        ),
      ),
    );
  }
}
