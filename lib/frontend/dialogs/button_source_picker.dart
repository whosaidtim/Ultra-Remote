import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/catalog/catalog_repository.dart';
import '../../backend/ir/ir_code_describer.dart';
import '../../backend/models/catalog_models.dart';
import '../../backend/models/ir_code.dart';
import '../../backend/models/remote_device.dart';
import '../../backend/models/room.dart';
import '../../backend/repositories/remote_repository.dart';
import '../../backend/repositories/room_repository.dart';
import '../../backend/util/button_naming.dart';
import '../providers/app_providers.dart';
import '../widgets/source_badge.dart';
import '../utils/feedback.dart';
import '../utils/haptics.dart';
import '../utils/icon_catalog.dart';

/// Übernommene Taste aus dem Quellen-Auswahl-Dialog
/// ([showButtonSourcePicker]).
///
/// Enthält alles, was der aufrufende Editor braucht, um die Taste
/// anzulegen: die Bezeichnung, einen optionalen Symbol-Schlüssel und
/// das kopierte IR-Signal.
class PickedButtonSource {
  /// Anzeigename der Taste (z. B. „Ein/Aus“).
  final String label;

  /// Icon-Schlüssel oder `null`, wenn die Quelle kein Symbol vorgibt.
  final String? iconKey;

  /// Das kopierte Signal.
  final IrCode code;

  const PickedButtonSource({
    required this.label,
    this.iconKey,
    required this.code,
  });
}

/// Auswahl-Bereich im Dialog.
enum _PickerTab {
  /// Eigene, bereits gespeicherte Fernbedienungen.
  ownRemotes,

  /// Eingebaute Gerätedatenbank (Katalog).
  database,
}

/// Stöber-Modus im Datenbank-Bereich.
enum _DbBrowseMode {
  /// Nach Marke stöbern (Standard): Marken → Geräte → Signale.
  brand,

  /// Nach Kategorie stöbern: Kategorien → Geräte → Signale.
  category,
}

/// Eigene Fernbedienungen samt Räumen – die Räume werden für die
/// Gruppierung nach Räumen und für die Suche nach dem Raumnamen
/// gebraucht.
class _OwnRemotesData {
  final List<RemoteWithKeys> remotes;
  final List<Room> rooms;

  const _OwnRemotesData({required this.remotes, required this.rooms});
}

/// Eine nach Raum gebildete Gruppe der eigenen Fernbedienungen.
/// `room == null` bedeutet „ohne Raum" (Startbildschirm, wie dort
/// mit „Fernbedienungen" überschrieben).
class _RemoteGroup {
  final Room? room;
  final String title;
  final List<RemoteWithKeys> remotes;

  const _RemoteGroup({
    required this.room,
    required this.title,
    required this.remotes,
  });
}

/// Prüft, ob eine eigene Fernbedienung zur Suche passt: Name,
/// Hersteller, Kategorie-Label oder Raumname (alle kleingeschrieben,
/// wie bisher beim Namen).
bool _ownRemoteMatchesQuery(
  RemoteWithKeys remote,
  Map<String, Room> roomsById,
  String query,
) {
  if (query.isEmpty) return true;
  final device = remote.device;
  if (device.name.toLowerCase().contains(query)) return true;
  final brand = device.brand;
  if (brand != null && brand.toLowerCase().contains(query)) return true;
  if (device.category.label.toLowerCase().contains(query)) return true;
  final roomId = device.roomId;
  final room = roomId == null ? null : roomsById[roomId];
  return room != null && room.name.toLowerCase().contains(query);
}

/// Gruppiert die Fernbedienungen nach Räumen (wie am Startbildschirm):
/// zuerst die Gruppe ohne Raum, danach je ein Abschnitt pro Raum in
/// alphabetischer Reihenfolge. Fernbedienungen, deren Raum nicht
/// (mehr) existiert, fallen in die Ohne-Raum-Gruppe. Innerhalb einer
/// Gruppe wird alphabetisch nach Namen sortiert; leere Gruppen
/// entfallen.
List<_RemoteGroup> _groupOwnRemotes(
  List<RemoteWithKeys> remotes,
  List<Room> rooms,
) {
  final roomsById = <String, Room>{for (final room in rooms) room.id: room};
  final sortedRooms = <Room>[...rooms]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final withoutRoom = <RemoteWithKeys>[];
  final byRoom = <String, List<RemoteWithKeys>>{};
  for (final remote in remotes) {
    final roomId = remote.device.roomId;
    final room = roomId == null ? null : roomsById[roomId];
    if (room == null) {
      withoutRoom.add(remote);
    } else {
      (byRoom[room.id] ??= <RemoteWithKeys>[]).add(remote);
    }
  }
  int byName(RemoteWithKeys a, RemoteWithKeys b) =>
      a.device.name.toLowerCase().compareTo(b.device.name.toLowerCase());
  withoutRoom.sort(byName);
  final groups = <_RemoteGroup>[];
  if (withoutRoom.isNotEmpty) {
    groups.add(
      _RemoteGroup(room: null, title: 'Fernbedienungen', remotes: withoutRoom),
    );
  }
  for (final room in sortedRooms) {
    final roomRemotes = byRoom[room.id];
    if (roomRemotes == null || roomRemotes.isEmpty) continue;
    roomRemotes.sort(byName);
    groups.add(
      _RemoteGroup(room: room, title: room.name, remotes: roomRemotes),
    );
  }
  return groups;
}

/// Zeigt den Auswahl-Dialog zum Übernehmen einer Taste aus den eigenen
/// Fernbedienungen oder aus der eingebauten Gerätedatenbank.
///
/// [ref] wird verwendet, um das Fernbedienungs- und das Raum-Repository
/// sowie den Gerätekatalog zu laden. Liefert die gewählte Taste oder
/// `null`, wenn der Nutzer abbricht.
///
/// [initialSource] wählt den Startbereich (`own` = eigene
/// Fernbedienungen, `catalog` = Datenbank). Mit
/// [showSourceSwitch] = false wird der Bereichs-Schalter oben im
/// Dialog ausgeblendet – für Aufrufer, die die Quelle bereits
/// vorher ausgewählt haben (kein doppelter Wechsel nötig).
Future<PickedButtonSource?> showButtonSourcePicker(
  BuildContext context,
  WidgetRef ref, {
  String initialSource = 'own',
  bool showSourceSwitch = true,
}) {
  final remoteRepository = ref.read(remoteRepositoryProvider);
  final roomRepository = ref.read(roomRepositoryProvider);
  final catalogRepository = ref.read(catalogRepositoryProvider);
  final irSendService = ref.read(irSendServiceProvider);
  return showDialog<PickedButtonSource>(
    context: context,
    builder: (context) => _ButtonSourcePickerDialog(
      remoteRepository: remoteRepository,
      roomRepository: roomRepository,
      catalogRepository: catalogRepository,
      irSendService: irSendService,
      initialTab: initialSource == 'catalog'
          ? _PickerTab.database
          : _PickerTab.ownRemotes,
      showSourceSwitch: showSourceSwitch,
    ),
  );
}

/// Dialog mit zwei Bereichen: „Eigene Fernbedienungen“ zeigt alle
/// gespeicherten Fernbedienungen samt Tasten; „Datenbank“ führt in
/// einem Dialog über Marken oder Kategorien und Geräte zu den
/// Signalen des Gerätekatalogs. Antippen einer Taste schließt den
/// Dialog mit der übernommenen Quelle.
class _ButtonSourcePickerDialog extends StatefulWidget {
  final RemoteRepository remoteRepository;

  /// Raum-Repository für die Gruppierung der eigenen Fernbedienungen
  /// nach Räumen und die Suche nach dem Raumnamen.
  final RoomRepository roomRepository;
  final CatalogRepository? catalogRepository;

  /// Dienst zum Testen eines Signals direkt im Picker (ohne die
  /// Auswahl zu übernehmen).
  final IrSendService irSendService;

  /// Startbereich des Dialogs (siehe [showButtonSourcePicker]).
  final _PickerTab initialTab;

  /// Ob der Bereichs-Schalter oben angezeigt wird. Ausgeblendet,
  /// wenn der Aufrufer die Quelle bereits vorher gewählt hat.
  final bool showSourceSwitch;

  const _ButtonSourcePickerDialog({
    required this.remoteRepository,
    required this.roomRepository,
    required this.catalogRepository,
    required this.irSendService,
    required this.initialTab,
    required this.showSourceSwitch,
  });

  @override
  State<_ButtonSourcePickerDialog> createState() =>
      _ButtonSourcePickerDialogState();
}

class _ButtonSourcePickerDialogState extends State<_ButtonSourcePickerDialog> {
  late _PickerTab _tab;

  /// `true`, während ein Signal-Test über den Sende-Button läuft –
  /// deaktiviert alle Test-Buttons, damit nicht mehrfach gesendet wird.
  bool _testing = false;

  // --- Eigene Fernbedienungen -----------------------------------------
  final TextEditingController _ownSearchController = TextEditingController();
  late final Future<_OwnRemotesData> _ownRemotesFuture;

  // --- Gerätedatenbank ---------------------------------------------------
  final TextEditingController _brandSearchController = TextEditingController();
  Timer? _brandSearchDebounce;

  // Angewandter Suchbegriff (erst nach dem Debounce gesetzt). Das
  // Suchfeld wird je nach Schritt für die Marken-, die Kategorie-
  // oder (im Kategorie-Modus) die Geräte-Suche verwendet.
  String _brandQuery = '';

  List<CatalogBrand>? _brands;
  bool _brandsLoading = false;
  String? _brandsError;

  /// Aktueller Stöber-Modus im Datenbank-Bereich (Standard: Marke).
  _DbBrowseMode _dbBrowseMode = _DbBrowseMode.brand;

  List<CatalogCategory>? _categories;
  bool _categoriesLoading = false;
  String? _categoriesError;

  CatalogCategory? _selectedCategory;

  CatalogBrand? _selectedBrand;
  List<CatalogDevice>? _devices;
  bool _devicesLoading = false;
  String? _devicesError;

  CatalogDevice? _selectedDevice;
  List<CatalogSignal>? _signals;
  bool _signalsLoading = false;
  String? _signalsError;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
    _ownRemotesFuture = _loadOwnRemotes();
    if (widget.catalogRepository != null) {
      _brandsLoading = true;
      unawaited(_loadBrands());
      _categoriesLoading = true;
      unawaited(_loadCategories());
    }
  }

  @override
  void dispose() {
    _brandSearchDebounce?.cancel();
    _ownSearchController.dispose();
    _brandSearchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Auswahl
  // ---------------------------------------------------------------------

  /// Schließt den Dialog mit der übernommenen Taste.
  void _pick(String label, String? iconKey, IrCode code) {
    Haptics.tap();
    Navigator.of(context)
        .pop(PickedButtonSource(label: label, iconKey: iconKey, code: code));
  }

  /// Sendet ein Signal nur zum Testen (ohne die Auswahl zu verändern):
  /// Das Ergebnis wird wie überall über [showSendOutcome] angezeigt.
  /// Der Test-Button liegt als eigenes Gesture-Widget in der Zeile,
  /// sein Tippen löst daher nicht das `onTap` der Zeile aus.
  Future<void> _testSignal(IrCode code) async {
    if (_testing) return;
    Haptics.tap();
    setState(() => _testing = true);
    try {
      final outcome = await widget.irSendService.sendCode(code);
      if (!mounted) return;
      showSendOutcome(context, outcome);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  /// Sende-Button als `trailing` jeder wählbaren Taste; während eines
  /// laufenden Tests deaktiviert.
  Widget _buildTestButton(IrCode code) {
    return IconButton(
      tooltip: 'Signal testen',
      icon: const Icon(Icons.send_outlined),
      onPressed: _testing ? null : () => unawaited(_testSignal(code)),
    );
  }

  // ---------------------------------------------------------------------
  // Eigene Fernbedienungen: Suche
  // ---------------------------------------------------------------------

  void _clearOwnSearch() {
    Haptics.tap();
    _ownSearchController.clear();
    setState(() {});
  }

  String get _ownQuery => _ownSearchController.text.trim().toLowerCase();

  /// Lädt die eigenen Fernbedienungen und die Räume (für Gruppierung
  /// und Suche). Schlagen nur die Räume fehl, wird mit einer leeren
  /// Raumliste weitergearbeitet – dann landen alle Fernbedienungen in
  /// der Ohne-Raum-Gruppe.
  Future<_OwnRemotesData> _loadOwnRemotes() async {
    final remotes = await widget.remoteRepository.getAllRemotesWithKeys();
    List<Room> rooms;
    try {
      rooms = await widget.roomRepository.getRooms();
    } catch (_) {
      rooms = const <Room>[];
    }
    return _OwnRemotesData(remotes: remotes, rooms: rooms);
  }

  // ---------------------------------------------------------------------
  // Gerätedatenbank: Laden
  // ---------------------------------------------------------------------

  /// Lädt alle Marken einmalig (ohne Kategorie); die Suche filtert
  /// danach lokal auf dieser Liste.
  Future<void> _loadBrands() async {
    final catalog = widget.catalogRepository;
    if (catalog == null) return;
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

  /// Lädt alle Kategorien einmalig (wie die Marken); die Suche
  /// filtert danach lokal auf dieser Liste.
  Future<void> _loadCategories() async {
    final catalog = widget.catalogRepository;
    if (catalog == null) return;
    try {
      final categories = await Future<List<CatalogCategory>>.microtask(
        () => catalog.getCategories(),
      );
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _categoriesLoading = false;
        _categoriesError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _categoriesLoading = false;
        _categoriesError = 'Die Kategorien konnten nicht geladen werden.';
      });
    }
  }

  /// Lädt die Geräte der gewählten Marke.
  Future<void> _loadDevices(CatalogBrand brand) async {
    final catalog = widget.catalogRepository;
    if (catalog == null) return;
    setState(() {
      _selectedBrand = brand;
      _selectedCategory = null;
      _selectedDevice = null;
      _signals = null;
      _signalsError = null;
      _signalsLoading = false;
      _devices = null;
      _devicesLoading = true;
      _devicesError = null;
    });
    try {
      final devices = await Future<List<CatalogDevice>>.microtask(
        () => catalog.getDevices(brandId: brand.id),
      );
      if (!mounted) return;
      // Der Nutzer hat die Marke inzwischen gewechselt oder ist
      // zurück zu den Marken gegangen – dann das Ergebnis verwerfen.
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

  /// Lädt die Geräte der gewählten Kategorie (alle Marken). Die
  /// Suche der Kategorie-Ebene gilt nicht für die Geräte-Ebene,
  /// deshalb wird sie beim Wechsel hierher verworfen.
  Future<void> _loadCategoryDevices(CatalogCategory category) async {
    final catalog = widget.catalogRepository;
    if (catalog == null) return;
    _brandSearchDebounce?.cancel();
    _brandSearchController.clear();
    setState(() {
      _brandQuery = '';
      _selectedCategory = category;
      _selectedBrand = null;
      _selectedDevice = null;
      _signals = null;
      _signalsError = null;
      _signalsLoading = false;
      _devices = null;
      _devicesLoading = true;
      _devicesError = null;
    });
    try {
      final devices = await Future<List<CatalogDevice>>.microtask(
        () => catalog.getDevicesInCategory(category.slug),
      );
      if (!mounted) return;
      // Der Nutzer hat die Kategorie inzwischen gewechselt, ist
      // zurück zu den Kategorien gegangen oder hat den Modus
      // gewechselt – dann das Ergebnis verwerfen.
      if (_selectedCategory?.slug != category.slug) return;
      setState(() {
        _devices = devices;
        _devicesLoading = false;
        _devicesError = null;
      });
    } catch (_) {
      if (!mounted) return;
      if (_selectedCategory?.slug != category.slug) return;
      setState(() {
        _devicesLoading = false;
        _devicesError = 'Die Geräte konnten nicht geladen werden.';
      });
    }
  }

  /// Lädt die Signale des gewählten Geräts.
  Future<void> _loadSignals(CatalogDevice device) async {
    final catalog = widget.catalogRepository;
    if (catalog == null) return;
    setState(() {
      _selectedDevice = device;
      _signals = null;
      _signalsLoading = true;
      _signalsError = null;
    });
    try {
      final signals = await Future<List<CatalogSignal>>.microtask(
        () => catalog.getSignals(device.id),
      );
      if (!mounted) return;
      if (_selectedDevice?.id != device.id) return;
      setState(() {
        _signals = signals;
        _signalsLoading = false;
        _signalsError = null;
      });
    } catch (_) {
      if (!mounted) return;
      if (_selectedDevice?.id != device.id) return;
      setState(() {
        _signalsLoading = false;
        _signalsError = 'Die Signale konnten nicht geladen werden.';
      });
    }
  }

  /// Wechselt den Stöber-Modus im Datenbank-Bereich. Dabei werden
  /// die Auswahl (Marke/Kategorie, Gerät, Signale) und die Suche
  /// verworfen – es geht zurück auf die oberste Ebene des neuen
  /// Modus (Marken- bzw. Kategorie-Liste).
  void _setDbBrowseMode(_DbBrowseMode mode) {
    if (mode == _dbBrowseMode) return;
    Haptics.tap();
    _brandSearchDebounce?.cancel();
    _brandSearchController.clear();
    setState(() {
      _dbBrowseMode = mode;
      _brandQuery = '';
      _selectedBrand = null;
      _selectedCategory = null;
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
      _selectedDevice = null;
      _signals = null;
      _signalsLoading = false;
      _signalsError = null;
    });
  }

  /// Zurück zur Markenliste (wirft Geräte- und Signalauswahl weg).
  void _backToBrands() {
    Haptics.tap();
    setState(() {
      _selectedBrand = null;
      _selectedCategory = null;
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
      _selectedDevice = null;
      _signals = null;
      _signalsLoading = false;
      _signalsError = null;
    });
  }

  /// Zurück zur Kategorie-Liste (wirft Geräte- und Signalauswahl
  /// sowie die Geräte-Suche weg).
  void _backToCategories() {
    Haptics.tap();
    _brandSearchDebounce?.cancel();
    _brandSearchController.clear();
    setState(() {
      _brandQuery = '';
      _selectedCategory = null;
      _devices = null;
      _devicesLoading = false;
      _devicesError = null;
      _selectedDevice = null;
      _signals = null;
      _signalsLoading = false;
      _signalsError = null;
    });
  }

  /// Zurück zur Geräteliste der gewählten Marke bzw. Kategorie.
  void _backToDevices() {
    Haptics.tap();
    setState(() {
      _selectedDevice = null;
      _signals = null;
      _signalsLoading = false;
      _signalsError = null;
    });
  }

  // ---------------------------------------------------------------------
  // Gerätedatenbank: Markensuche (Debounce ~300 ms, Filter lokal)
  // ---------------------------------------------------------------------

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

  List<CatalogCategory> get _filteredCategories {
    final categories = _categories ?? const <CatalogCategory>[];
    final query = _brandQuery.trim().toLowerCase();
    if (query.isEmpty) return categories;
    return <CatalogCategory>[
      for (final category in categories)
        if (category.label.toLowerCase().contains(query)) category,
    ];
  }

  /// Anzeigename der Marke eines Geräts aus der Kategorie-Ansicht:
  /// der kanonische Markenname, bei unbekannter Marke das
  /// Kategorie-Label als Ersatz.
  String _brandLabelForDevice(CatalogDevice device, CatalogCategory category) =>
      widget.catalogRepository?.brandNameForId(device.brandId) ??
      category.label;

  /// Untertitel einer Datenbank-Geräte-Zeile: links der bisherige
  /// Text (Kategorie im Marken-Modus, Marke im Kategorie-Modus, mit
  /// Ellipsis), rechts daneben das Quellen-Badge des Geräts. Das
  /// Badge steht bewusst in der Untertitel- statt in der Titelzeile,
  /// damit der Gerätename unverändert kürzen kann und nichts
  /// überläuft (auch mit der Ahem-Schrift in Tests). Ohne Herkunft
  /// (`sourceLabel` leer) bleibt der Untertitel ein reines Textfeld
  /// – kein Abstand, kein Badge.
  Widget _catalogDeviceSubtitle(
    ColorScheme scheme,
    String text,
    CatalogDevice device,
  ) {
    final textWidget = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
    );
    if (device.sourceLabel.trim().isEmpty) return textWidget;
    return Row(
      children: <Widget>[
        Expanded(child: textWidget),
        const SizedBox(width: 8),
        SourceBadge(label: device.sourceLabel),
      ],
    );
  }

  /// Geräte der Kategorie-Ansicht, gefiltert nach Name und Marke.
  List<CatalogDevice> _filteredCategoryDevices(CatalogCategory category) {
    final devices = _devices ?? const <CatalogDevice>[];
    final query = _brandQuery.trim().toLowerCase();
    if (query.isEmpty) return devices;
    return <CatalogDevice>[
      for (final device in devices)
        if (device.name.toLowerCase().contains(query) ||
            _brandLabelForDevice(
              device,
              category,
            ).toLowerCase().contains(query))
          device,
    ];
  }

  // ---------------------------------------------------------------------
  // Aufbau
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Feste, an die Bildschirmhöhe geklemmte Listenhöhe (Muster aus dem
    // Import-Dialog): KEIN Flexible/shrinkWrap in der Dialogspalte,
    // weil der AlertDialog intrinsische Maße abfragt und ein
    // shrinkWrap-Viewport keine liefern kann; die feste Höhe hält die
    // intrinsische Abfrage an der SizedBox an. `scrollable: true`
    // fängt Reste (Querformat, offene Tastatur) als Scrollen ab.
    final listHeight = (MediaQuery.sizeOf(context).height - 460)
        .clamp(160.0, 360.0)
        .toDouble();

    return AlertDialog(
      scrollable: true,
      icon: const Icon(Icons.touch_app),
      title: const Text('Taste übernehmen'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (widget.showSourceSwitch) ...<Widget>[
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<_PickerTab>(
                  showSelectedIcon: false,
                  segments: <ButtonSegment<_PickerTab>>[
                    ButtonSegment<_PickerTab>(
                      value: _PickerTab.ownRemotes,
                      label: Text(
                        'Eigene Fernbedienungen',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const ButtonSegment<_PickerTab>(
                      value: _PickerTab.database,
                      label: Text(
                        'Datenbank',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  selected: <_PickerTab>{_tab},
                  onSelectionChanged: (selection) {
                    Haptics.tap();
                    setState(() => _tab = selection.first);
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_tab == _PickerTab.ownRemotes)
              _buildOwnTab(scheme, listHeight)
            else
              _buildDatabaseTab(scheme, listHeight),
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

  // ---------------------------------------------------------------------
  // Tab „Eigene Fernbedienungen“
  // ---------------------------------------------------------------------

  Widget _buildOwnTab(ColorScheme scheme, double listHeight) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextField(
          controller: _ownSearchController,
          // Bewusst KEIN Auto-Fokus: Die Tastatur soll sich erst öffnen,
          // wenn der Nutzer das Suchfeld selbst antippt.
          autofocus: false,
          decoration: InputDecoration(
            labelText: 'Fernbedienung suchen',
            hintText: 'Name der Fernbedienung',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _ownSearchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Suche löschen',
                    icon: const Icon(Icons.clear),
                    onPressed: _clearOwnSearch,
                  ),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildOwnRemotesList(scheme)),
      ],
    );
  }

  Widget _buildOwnRemotesList(ColorScheme scheme) {
    return FutureBuilder<_OwnRemotesData>(
      future: _ownRemotesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return _buildLoadingHint();
        }
        if (snapshot.hasError) {
          return _buildPlaceholder(
            scheme,
            icon: Icons.error_outline,
            text: 'Die Fernbedienungen konnten nicht geladen werden.',
          );
        }
        final data = snapshot.data;
        final remotes = data?.remotes ?? const <RemoteWithKeys>[];
        final rooms = data?.rooms ?? const <Room>[];
        if (remotes.isEmpty) {
          return _buildPlaceholder(
            scheme,
            icon: Icons.settings_remote,
            text:
                'Noch keine Fernbedienungen vorhanden. Lege zuerst '
                'eine Fernbedienung an, um ihre Tasten zu übernehmen.',
          );
        }
        final roomsById = <String, Room>{
          for (final room in rooms) room.id: room,
        };
        final query = _ownQuery;
        final filtered = <RemoteWithKeys>[
          for (final remote in remotes)
            if (_ownRemoteMatchesQuery(remote, roomsById, query)) remote,
        ];
        if (filtered.isEmpty) {
          return _buildPlaceholder(
            scheme,
            icon: Icons.search_off,
            text: 'Keine Fernbedienung mit diesem Namen gefunden.',
          );
        }
        final groups = _groupOwnRemotes(filtered, rooms);
        // Flache Einträge für den Builder: Kopfzeile ([_RemoteGroup])
        // gefolgt von den Fernbedienungen der Gruppe.
        final entries = <Object>[
          for (final group in groups) ...<Object>[group, ...group.remotes],
        ];
        return ListView.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            if (entry is _RemoteGroup) {
              return _buildGroupHeader(scheme, entry);
            }
            return _buildOwnRemoteTile(scheme, entry as RemoteWithKeys);
          },
        );
      },
    );
  }

  /// Kopfzeile einer Raumgruppe: „Fernbedienungen" ohne Raum (wie am
  /// Startbildschirm), sonst Raum-Symbol und Raumname, plus Anzahl.
  Widget _buildGroupHeader(ColorScheme scheme, _RemoteGroup group) {
    final room = group.room;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: <Widget>[
          if (room != null) ...<Widget>[
            Icon(
              IconCatalog.roomIcon(room.iconKey),
              size: 20,
              color: scheme.primary,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              group.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${group.remotes.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Eine eigene Fernbedienung als aufklappbare Zeile mit ihren Tasten.
  Widget _buildOwnRemoteTile(ColorScheme scheme, RemoteWithKeys remote) {
    final device = remote.device;
    return ExpansionTile(
      key: ValueKey<String>('own-remote-${device.id}'),
      leading: Icon(
        IconCatalog.deviceIcon(device.iconKey),
        color: scheme.primary,
      ),
      title: Text(
        device.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        _remoteSubtitle(remote),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
      ),
      children: remote.keys.isEmpty
          ? <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(
                  'Keine Tasten vorhanden.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ]
          : <Widget>[
              for (final key in remote.keys)
                ListTile(
                  contentPadding: const EdgeInsets.only(left: 40, right: 16),
                  leading: _buildKeyIconPreview(scheme, key.iconKey),
                  title: Text(
                    key.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    IrCodeDescriber.describe(key.code),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: _buildTestButton(key.code),
                  onTap: () => _pick(key.label, key.iconKey, key.code),
                ),
            ],
    );
  }

  /// Untertitel einer eigenen Fernbedienung: Hersteller (falls
  /// gesetzt), sonst Kategorie, jeweils mit der Tastenanzahl.
  String _remoteSubtitle(RemoteWithKeys remote) {
    final count = remote.keys.length;
    final countText = count == 1 ? '1 Taste' : '$count Tasten';
    final brand = remote.device.brand?.trim() ?? '';
    final label = brand.isNotEmpty ? brand : remote.device.category.label;
    return '$label · $countText';
  }

  // ---------------------------------------------------------------------
  // Tab „Datenbank“
  // ---------------------------------------------------------------------

  Widget _buildDatabaseTab(ColorScheme scheme, double listHeight) {
    if (widget.catalogRepository == null) {
      return SizedBox(
        height: listHeight,
        child: _buildPlaceholder(
          scheme,
          icon: Icons.storage_outlined,
          text: 'Gerätedatenbank nicht verfügbar',
        ),
      );
    }
    final Widget step;
    final device = _selectedDevice;
    if (device != null) {
      step = _buildSignalsStep(scheme, listHeight, device);
    } else if (_dbBrowseMode == _DbBrowseMode.category) {
      final category = _selectedCategory;
      step = category != null
          ? _buildCategoryDevicesStep(scheme, listHeight, category)
          : _buildCategoriesStep(scheme, listHeight);
    } else {
      final brand = _selectedBrand;
      step = brand != null
          ? _buildDevicesStep(scheme, listHeight, brand)
          : _buildBrandsStep(scheme, listHeight);
    }
    // Der Modus-Umschalter sitzt oben im Datenbank-Bereich, direkt
    // über der jeweiligen Schritt-Ansicht (inkl. Suchfeld und
    // Liste), und ist in allen Datenbank-Schritten erreichbar.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildDbBrowseSwitch(),
        const SizedBox(height: 12),
        step,
      ],
    );
  }

  /// Umschalter zwischen Marken- und Kategorie-Ansicht im
  /// Datenbank-Bereich.
  Widget _buildDbBrowseSwitch() {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<_DbBrowseMode>(
        showSelectedIcon: false,
        segments: const <ButtonSegment<_DbBrowseMode>>[
          ButtonSegment<_DbBrowseMode>(
            value: _DbBrowseMode.brand,
            icon: Icon(Icons.business_outlined),
            label: Text('Marke', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          ButtonSegment<_DbBrowseMode>(
            value: _DbBrowseMode.category,
            icon: Icon(Icons.category_outlined),
            label: Text(
              'Kategorie',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
        selected: <_DbBrowseMode>{_dbBrowseMode},
        onSelectionChanged: (selection) => _setDbBrowseMode(selection.first),
      ),
    );
  }

  /// Schritt 1: Markensuche und Markenliste.
  Widget _buildBrandsStep(ColorScheme scheme, double listHeight) {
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
        SizedBox(height: listHeight, child: _buildBrandList(scheme)),
      ],
    );
  }

  Widget _buildBrandList(ColorScheme scheme) {
    if (_brandsLoading && _brands == null) {
      return _buildLoadingHint();
    }
    if (_brandsError != null && _brands == null) {
      return _buildPlaceholder(
        scheme,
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
      return _buildPlaceholder(
        scheme,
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
          leading: _buildIconPreview(scheme, Icons.sell_outlined),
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
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadDevices(brand));
          },
        );
      },
    );
  }

  /// Kategorie-Modus, Schritt 1: Kategorisuche und Kategorie-Liste.
  Widget _buildCategoriesStep(ColorScheme scheme, double listHeight) {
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
            labelText: 'Kategorie suchen',
            hintText: 'z. B. Fernseher, Soundbars',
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
        SizedBox(height: listHeight, child: _buildCategoryList(scheme)),
      ],
    );
  }

  Widget _buildCategoryList(ColorScheme scheme) {
    if (_categoriesLoading && _categories == null) {
      return _buildLoadingHint();
    }
    if (_categoriesError != null && _categories == null) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.error_outline,
        text: _categoriesError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            setState(() {
              _categoriesLoading = true;
              _categoriesError = null;
            });
            unawaited(_loadCategories());
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final categories = _filteredCategories;
    if (categories.isEmpty) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.search_off,
        text: _brandQuery.trim().isEmpty
            ? 'Keine Kategorien in der Datenbank gefunden.'
            : 'Keine Kategorie mit diesem Namen gefunden.',
      );
    }
    return ListView.builder(
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final category = categories[index];
        return ListTile(
          leading: _buildIconPreview(scheme, Icons.category_outlined),
          title: Text(
            category.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            category.deviceCount == 1
                ? '1 Gerät'
                : '${category.deviceCount} Geräte',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadCategoryDevices(category));
          },
        );
      },
    );
  }

  /// Schritt 2: Geräte der gewählten Marke.
  Widget _buildDevicesStep(
    ColorScheme scheme,
    double listHeight,
    CatalogBrand brand,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildStepHeader(
          scheme,
          title: brand.name,
          subtitle: 'Gerät auswählen',
          onBack: _backToBrands,
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildDeviceList(scheme, brand)),
      ],
    );
  }

  Widget _buildDeviceList(ColorScheme scheme, CatalogBrand brand) {
    if (_devicesLoading && _devices == null) {
      return _buildLoadingHint();
    }
    if (_devicesError != null && _devices == null) {
      return _buildPlaceholder(
        scheme,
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
      return _buildPlaceholder(
        scheme,
        icon: Icons.search_off,
        text: 'Für diese Marke gibt es keine Geräte in der Datenbank.',
      );
    }
    return ListView.builder(
      itemCount: devices.length,
      itemBuilder: (context, index) {
        final device = devices[index];
        return ListTile(
          leading: _buildIconPreview(scheme, Icons.settings_remote),
          title: Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: _catalogDeviceSubtitle(
            scheme,
            CatalogRepository.labelForCategory(device.category),
            device,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadSignals(device));
          },
        );
      },
    );
  }

  /// Kategorie-Modus, Schritt 2: Geräte der gewählten Kategorie.
  /// Das Suchfeld filtert hier nach Geräte-Name und Marke.
  Widget _buildCategoryDevicesStep(
    ColorScheme scheme,
    double listHeight,
    CatalogCategory category,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildStepHeader(
          scheme,
          title: category.label,
          subtitle: 'Gerät auswählen',
          onBack: _backToCategories,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _brandSearchController,
          // Bewusst KEIN Auto-Fokus: Die Tastatur soll sich erst öffnen,
          // wenn der Nutzer das Suchfeld selbst antippt.
          autofocus: false,
          decoration: InputDecoration(
            labelText: 'Gerät suchen',
            hintText: 'Name oder Marke',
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
        SizedBox(
          height: listHeight,
          child: _buildCategoryDeviceList(scheme, category),
        ),
      ],
    );
  }

  Widget _buildCategoryDeviceList(
    ColorScheme scheme,
    CatalogCategory category,
  ) {
    if (_devicesLoading && _devices == null) {
      return _buildLoadingHint();
    }
    if (_devicesError != null && _devices == null) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.error_outline,
        text: _devicesError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            unawaited(_loadCategoryDevices(category));
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final devices = _devices ?? const <CatalogDevice>[];
    if (devices.isEmpty) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.search_off,
        text: 'Für diese Kategorie gibt es keine Geräte in der Datenbank.',
      );
    }
    final filtered = _filteredCategoryDevices(category);
    if (filtered.isEmpty) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.search_off,
        text: 'Kein Gerät mit diesem Namen gefunden.',
      );
    }
    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final device = filtered[index];
        return ListTile(
          leading: _buildIconPreview(scheme, Icons.settings_remote),
          title: Text(
            device.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: _catalogDeviceSubtitle(
            scheme,
            _brandLabelForDevice(device, category),
            device,
          ),
          trailing: Icon(
            Icons.chevron_right,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          onTap: () {
            Haptics.tap();
            unawaited(_loadSignals(device));
          },
        );
      },
    );
  }

  /// Schritt 3: Signale des gewählten Geräts.
  Widget _buildSignalsStep(
    ColorScheme scheme,
    double listHeight,
    CatalogDevice device,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _buildStepHeader(
          scheme,
          title: device.name,
          subtitle: 'Taste auswählen',
          onBack: _backToDevices,
        ),
        const SizedBox(height: 8),
        SizedBox(height: listHeight, child: _buildSignalList(scheme, device)),
      ],
    );
  }

  Widget _buildSignalList(ColorScheme scheme, CatalogDevice device) {
    if (_signalsLoading && _signals == null) {
      return _buildLoadingHint();
    }
    if (_signalsError != null && _signals == null) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.error_outline,
        text: _signalsError!,
        action: TextButton(
          onPressed: () {
            Haptics.tap();
            unawaited(_loadSignals(device));
          },
          child: const Text('Erneut versuchen'),
        ),
      );
    }
    final signals = _signals ?? const <CatalogSignal>[];
    if (signals.isEmpty) {
      return _buildPlaceholder(
        scheme,
        icon: Icons.search_off,
        text: 'Für dieses Gerät gibt es keine Signale in der Datenbank.',
      );
    }
    return ListView.builder(
      itemCount: signals.length,
      itemBuilder: (context, index) {
        final signal = signals[index];
        final naming = ButtonNaming.describe(signal.name);
        return ListTile(
          leading: _buildKeyIconPreview(scheme, naming.iconKey),
          title: Text(
            naming.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            IrCodeDescriber.describe(signal.code),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          trailing: _buildTestButton(signal.code),
          onTap: () => _pick(naming.label, naming.iconKey, signal.code),
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Gemeinsame Bausteine
  // ---------------------------------------------------------------------

  /// Kopfzeile der Datenbank-Schritte 2 und 3 mit Zurück-Button.
  Widget _buildStepHeader(
    ColorScheme scheme, {
    required String title,
    required String subtitle,
    required VoidCallback onBack,
  }) {
    return Row(
      children: <Widget>[
        IconButton(
          tooltip: 'Zurück',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back),
        ),
        const SizedBox(width: 4),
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
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Vorschau für Tasten-Symbole per Schlüssel: eigene Glyphen
  /// (Sonne +/−, K+/K−) über den Widget-Helfer zeichnen. Ohne
  /// festgelegtes Symbol (`iconKey == null`) bleibt die Box leer –
  /// kein Ersatz-Icon.
  Widget _buildKeyIconPreview(ColorScheme scheme, String? iconKey) {
    final decoration = BoxDecoration(
      color: scheme.secondaryContainer,
      borderRadius: BorderRadius.circular(10),
    );
    if (iconKey == null) {
      return Container(width: 36, height: 36, decoration: decoration);
    }
    return Container(
      width: 36,
      height: 36,
      decoration: decoration,
      child: IconCatalog.iconWidget(
        iconKey,
        size: 18,
        color: scheme.onSecondaryContainer,
      ),
    );
  }

  /// Kleine Icon-Vorschau in einer 36-dp-Box (Fallback: Tastensymbol).
  Widget _buildIconPreview(ColorScheme scheme, IconData? icon) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon ?? Icons.touch_app,
        size: 18,
        color: scheme.onSecondaryContainer,
      ),
    );
  }

  /// Ladezustand mit kleinem Spinner.
  Widget _buildLoadingHint() {
    return const Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 2.5),
      ),
    );
  }

  /// Zentrierter Leer-/Fehlerzustand mit Icon, Text und optionaler Aktion.
  Widget _buildPlaceholder(
    ColorScheme scheme, {
    required IconData icon,
    required String text,
    Widget? action,
  }) {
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
            if (action != null) ...<Widget>[const SizedBox(height: 8), action],
          ],
        ),
      ),
    );
  }
}
