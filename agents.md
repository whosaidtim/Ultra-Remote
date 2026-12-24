# agents.md – Leitfaden für KI-Agenten

Diese Datei beschreibt alles Wichtige rund um **Ultra Remote** für KI-Agenten und Mitwirkende: Aufbau, Konventionen, Befehle und Struktur. Sie wird bei jeder strukturellen Änderung aktualisiert.

## 1. Projektüberblick

- **App:** Ultra Remote – universelle IR-Blaster-Fernbedienung für Android
- **Flutter-Projektname:** `ultra_remote`
- **Android-App-ID / Namespace:** `de.whosaidtim.ultraremote`
- **Mindest-Android-Version:** API 24 (Android 7.0), Ziel-API 36, NDK 28.2.13676358
- **Repository:** `https://github.com/whosaidtim/Ultra-Remote` (privat, Branch `main`)
- **Lizenz:** GPL-3.0 (`LICENSE`). Übernahmen aus `iodn/android-ir-blaster` und `42sk/tvkill` (beide GPL-3.0) sind erlaubt; Flipper-IRDB ist CC0-1.0.
- **Sprache:** Deutsch ist verbindlich – UI-Texte, Dokumentation, Code-Kommentare und Commit-Messages immer auf Deutsch mit echten Umlauten (ä, ö, ü, ß), niemals `ae`/`oe`/`ue`/`ss` als Ersatz. Bezeichner im Code (Klassen, Methoden, Variablen) bleiben englisch, wie in Dart/Flutter üblich.
- **Navigation & Theme:** 4 Tabs (Start, Finder, TV-Killer, Einstellungen) über `go_router` (`StatefulShellRoute.indexedStack`); Makros wird über den Button oben rechts auf dem Startbildschirm geöffnet (Push auf `/macros` über den Root-Navigator). Material 3 / Material You mit Dynamic Colors und AMOLED-Dunkelmodus.

## 2. Arbeitsregeln

1. Jeder Arbeitsschritt wird einzeln, sauber und auf Deutsch (mit Umlauten) lokal committet. Gepusht (`git push`) wird ausschließlich auf ausdrückliche Anweisung des Nutzers – niemals automatisch.
2. Bei unklaren Anforderungen oder architektonischen Fragen wird nachgefragt, statt zu raten.
3. `agents.md` wird bei strukturellen Änderungen laufend aktualisiert.
4. Vor jedem Commit: `flutter analyze` und `flutter test` grün.
5. Keine Geheimnisse oder großen temporären Dateien ins Repository aufnehmen (Flipper-IRDB selbst wird nicht eingecheckt, nur die erzeugte Katalogdatenbank; `tool/bin/sqlite3.dll` ist lokal und ignoriert).
6. Commit-Messages mit Umlauten sicher über eine UTF-8-Datei und `git commit -F <datei>` übergeben (Windows-PowerShell-Kodierung).
7. Die App niemals eigenständig beenden, bauen, installieren oder starten (kein `flutter build`, kein `adb install/start/force-stop`); Restart und Hot Reload macht der Nutzer selbst in der IDE. `flutter analyze` und `flutter test` sind erlaubt.
8. Wo sinnvoll, Arbeit an Subagents delegieren (mehrere parallel, klar getrennte Dateien/Aufgaben), statt alles selbst nacheinander zu machen.

## 3. Technologie-Entscheidungen

| Thema | Entscheidung |
| --- | --- |
| UI-Toolkit | `material_ui` (eigenständiges Material-3-Paket; `package:flutter/material.dart` ist in Flutter 3.50 veraltet und wird nicht verwendet) |
| Dynamic Colors | `dynamic_color` 2.x (`DynamicColorBuilder`), Fallback-Theme mit Seed-Farbe |
| State Management | `flutter_riverpod` 3.x ohne Code-Generierung (`Notifier`, `AsyncNotifier`, `Provider`, `FutureProvider`, `StreamProvider`, funktionale `.family`-Provider) |
| Navigation | `go_router` 18.x mit `StatefulShellRoute.indexedStack`; Unterseiten auf dem Root-Navigator (`rootNavigatorKey`) |
| Lokale Datenbank | `drift` + `drift_flutter` (SQLite, reaktive Queries), Codegenerierung mit `build_runner` |
| Katalogdatenbank | `sqlite3` (Native Assets) auf `assets/catalog/flipper_irdb.db` |
| Markenlogos | `simple_icons` (offline gebündeltes Icon-Paket, CC0-Code) plus gebündelte SVG/PNG-Assets in `assets/brand_logos/` aus theSVG/Wikimedia Commons (PD-Textlogos); Markenrechte bleiben bei den Herstellern. `BrandMark` zeigt alles einfarbig schwarz/weiß (getönt oder Graustufen), Fallback Initialen |
| Smart-Discovery | `multicast_dns` (reines Dart, Flutter-Team; bewusst **kein** `nsd`, dessen Android-Modul noch Kotlin Gradle Plugin anwendet und eine Flutter-Warnung auslöst) für `_androidtvremote2._tcp` und `_googlecast._tcp`; Multicast-Sperre über eigenen Kanal in `MainActivity.kt` |
| Smart-Protokoll/TLS (Netzwerk) | Kein gRPC/Generator-Code: schlanker handgeschriebener Protobuf-Codec (`lib/backend/lan/protobuf_codec.dart`, Varint-Framing) über `SecureSocket` (dart:io); Client-Zertifikate via `basic_utils` (RSA 2048, SHA-256), Schlüssel/Zertifikate in `flutter_secure_storage`, Geräte-Metadaten in `shared_preferences` (kein Drift-Schemawechsel) |
| Spracheingabe | `speech_to_text` 7.x (lokale Android-Spracherkennung); Mikrofon-Berechtigung + RecognitionService-Abfrage im Manifest |
| Einstellungen | `shared_preferences` über `SettingsRepository` + `SettingsController` (AsyncNotifier) |
| Dateien/Teilen | `file_picker` 13.x (statische API `FilePicker.pickFiles` / `FilePicker.saveFile`), Teilen über eigenen Kotlin-Kanal + FileProvider |
| IR-Blaster | Eigener Kotlin-`MethodChannel` → `android.hardware.ConsumerIrManager` |
| Material-3-Oberfläche | Ausschließlich M3-Komponenten aus `material_ui` (kein `package:flutter/material.dart`): `DropdownMenu` statt `DropdownButtonFormField` (M2), `MenuAnchor`/`MenuItemButton` statt `PopupMenuButton` (M2), zentral gesetzte Themes für Dropdown-Menüs, Menüs, Icons, Switches, Checkboxen, Fortschrittsindikatoren und Slider in `app_theme.dart`; M2-Parameter `canvasColor` entfernt. Neue Auswahl-Widgets nur als M3-Varianten (`DropdownMenu`, `MenuAnchor`, `NavigationBar`, `SegmentedButton`) einführen. |

## 4. Ordnerstruktur

Das Flutter-Projekt liegt im Repository-Root. Die fachliche Trennung erfolgt über `lib/frontend/` und `lib/backend/`.

```
.
├── agents.md                     Diese Datei
├── README.md                     Projektbeschreibung, Funktionsliste, Build-Hinweise
├── LICENSE                       GPL-3.0
├── pubspec.yaml                  Abhängigkeiten, Assets
├── android/                      Natives Android-Projekt
│   └── app/src/main/
│       ├── AndroidManifest.xml   TRANSMIT_IR, Intent-Filter (.ultraremote), FileProvider
│       ├── kotlin/de/whosaidtim/ultraremote/
│       │   ├── MainActivity.kt       Registriert Channels, reicht Intents weiter
│       │   ├── IrBlasterChannel.kt   ConsumerIrManager (Executor) + Empfänger-Erkennung
│       │   └── FileIntentChannel.kt  Eingehende Dateien + Teilen über FileProvider
│       └── res/xml/file_paths.xml    FileProvider-Pfad „shared/“ im Cache
├── assets/
│   └── catalog/
│       ├── flipper_irdb.db       Gebündelte Gerätedatenbank (erzeugt, ca. 10 MB)
│       └── LICENSE-Flipper-IRDB.txt
├── lib/
│   ├── main.dart                 Einstiegspunkt: Settings, AppDatabase, Katalog, ProviderScope
│   ├── app.dart                  UltraRemoteApp: DynamicColorBuilder + MaterialApp.router
│   ├── backend/                  Fachlogik – ohne Widgets
│   │   ├── models/               Freie Modelle: ir_signal, ir_code, ir_key, remote_device, room,
│   │   │                         macro, sort_mode, sort_setting, catalog_models, app_settings,
│   │   │                         ultra_remote_package
│   │   ├── ir/                   protocol_definition, protocol_helpers, 22 Protokoll-Encoder unter
│   │   │                         protocols/, raw_signal_codec, pronto_codec, ir_encoder_registry,
│   │   │                         ir_code_describer, ir_validation_exception
│   │   ├── flipper/              flipper_ir_parser, flipper_signal_converter, flipper_importer
│   │   ├── exchange/             ultraremote_codec (JSON v1), ultraremote_service (Export/Import)
│   │   ├── macros/               macro_engine (unterbrechbare Pausen, Fortschritt)
│   │   ├── tv_killer/            tv_kill_data.dart (generiert), tv_killer_catalog, tv_killer_runner
│   │   ├── lan/                  lan_device (+ MediaInfo, Fake-Transport), protobuf_codec,
│   │   │                         android_tv_messages (RemoteKey, Polo), android_tv_lan_adapter
│   │   │                         (Client + Pairing), remote_adapter (Capabilities, IR-Adapter),
│   │   │                         roku/kodi/lg/samsung/sony/philips/panasonic/jellyfin/plex/vlc/
│   │                         sonos/avr-Adapters, smart_adapter_factory, http_transport,
│   │                         lan_stores, lan_certificate, lan_discovery (mDNS/SSDP/Scan),
│   │                         wake_on_lan
│   │   ├── catalog/              catalog_schema, catalog_database, catalog_repository, catalog_loader
│   │   ├── database/             tables.dart, app_database.dart (+ generiertes app_database.g.dart)
│   │   ├── repositories/         room_, remote_, sort_, macro_, settings_repository
│   │   ├── platform/             ir_transmitter (IrTransmitter, IrTransmissionException),
│   │   │                         file_intent_channel, lan_speech (LanSpeechService)
│   │   └── util/                 button_naming, formatting, ir_callbacks
│   └── frontend/                 Alles Sichtbare – nutzt nur die Backend-Schnittstellen
│       ├── theme/                app_theme.dart (Fallback-Seeds, AMOLED-Dark, Material-3-Komponenten)
│       ├── router/               app_router.dart (Shell + Unterseiten)
│       ├── providers/            app_ (Infrastruktur, Settings, IrSendService),
│       │                         home_, remote_, macro_, finder_, tv_killer_, lan_providers
│       ├── screens/
│       │   ├── shell/            app_shell.dart – NavigationBar (4 Tabs) + Empfang eingehender .ultraremote-Dateien
│       │   ├── home/             home_screen.dart – Favoriten, Fernbedienungen, Räume, Sortierung
│       │   ├── room/             room_screen.dart – Raum mit eigener Sortierung
│       │   ├── remote/           remote_screen.dart (WYSIWYG-Tastenraster), remote_editor_screen.dart (WYSIWYG-Editor)
│       │   ├── macros/           macros_screen.dart, macro_editor_screen.dart, macro_run_screen.dart
│       │   ├── finder/           signal_finder_screen.dart – Markenauswahl + Test-Fernbedienung
│       │   ├── tv_killer/        tv_killer_screen.dart
│       │   ├── lan/              lan_devices_screen.dart (Suche/Kopplung/Raum), lan_remote_screen.dart (Google-TV-Oberfläche)
│       │   ├── exchange/         exchange_screen.dart – ein Export-Button (Bottom-Sheet + Popup), ein Import-Button (Smart-Erkennung)
│       │   └── settings/         settings_screen.dart
│       ├── dialogs/              common_dialogs, room_dialog, room_actions, remote_dialog, remote_actions,
│       │                         room_picker_dialog, signal_editor_dialog, macro_dialog, delay_dialog,
│       │                         import_dialog, flipper_import_dialog
│       ├── widgets/              ir_button_tile, remote_tile, room_card (+ RoomTile), ir_hardware_banner,
│       │                         empty_state, section_header, sort_menu_button, icon_picker, color_picker
│       └── utils/                haptics, icon_catalog, feedback, export_files
├── tool/
│   ├── build_catalog.dart        Erzeugt assets/catalog/flipper_irdb.db aus einer Flipper-IRDB-Kopie
│   └── build_tvkill_data.py      Erzeugt lib/backend/tv_killer/tv_kill_data.dart aus 42sk/tvkill
└── test/
    ├── helpers/test_database.dart    In-Memory-AppDatabase für Tests
    ├── backend/                      ir/, flipper/, exchange/, catalog/, repositories_test,
    │                                 macro_tv_killer_test, platform_test
    └── widget/app_smoke_test.dart    Komplette-App-Widget-Tests (8 Tests)
```

## 5. Architektur

### Schichten

- **`lib/backend/`** enthält die gesamte Fachlogik. Modelle, IR-Logik, Parser und Engines sind reines Dart; Datenbank-, Katalog- und Platform-Channel-Zugriffe sind gekapselt. Backend-Code importiert **keine** Widgets.
- **`lib/frontend/`** enthält UI, Theme, Routing und Riverpod-Provider. Screens sind `ConsumerWidget`/`ConsumerStatefulWidget`; Schreibaktionen laufen über Repositories aus `app_providers.dart` bzw. Dialog-Helfer in `dialogs/*_actions.dart`.
- **Nativ (`android/`)**: Platform Channels `de.whosaidtim.ultraremote/ir` (Methoden: `hasIrEmitter`, `hasIrReceiver`, `getCarrierFrequencies`, `transmit`) und `de.whosaidtim.ultraremote/files` (Methoden: `getPendingImport`, `shareFile`; Rückruf `onFileImport`).
- **IR-Empfänger-Erkennung:** Android bietet keine offizielle API für IR-Empfänger. `IrBlasterChannel.detectIrReceiver()` prüft daher Hersteller-Features (`consumerir.receiver`, `ir.receiver`, `infrared.receiver` sowie Feature-Namen mit IR+receiver), `/dev/lirc*` und `/sys/class/rc`. Ergebnis landet als `IrHardwareInfo.hasIrReceiver` (Standard `false`).

### Datenfluss IR-Signal

1. Ein `IrCode` beschreibt ein Signal: Format (`protocol`, `pronto`, `raw`), Protokoll-ID, Parameter, Frequenz und Timing-Muster.
2. `IrEncoderRegistry.instance.compile(code)` erzeugt ein `IrSignal` (Frequenz + Puls-/Pausenfolge in µs). Protokolle mit Toggle-Bit (RC5, RC5X, RC6, Marantz, Thomson7) verwalten ihren Toggle-Zustand im Encoder (`preview: true` verändert ihn nicht).
3. `IrTransmitter.transmit(signal)` sendet über den Platform Channel an den `ConsumerIrManager`; ohne IR-Blaster wirft er eine `IrTransmissionException` mit deutscher Meldung. Einen Demo-Modus gibt es bewusst nicht.
4. `IrSendService.sendCode(code)` (Provider `irSendServiceProvider`) liefert ein `IrSendOutcome` (`ok`, `errorMessage`); `showSendOutcome` zeigt Fehler als Snackbar.
5. `IrHardwareBanner` (Widget `ir_hardware_banner.dart`) erscheint nur, wenn `hardwareInfoProvider` abgeschlossen ist und `hasIrEmitter == false` liefert – nie während der Prüfung und nie auf Geräten mit IR-Blaster. `IrHardwareBanner` wird auf allen Hauptbildschirmen sowie in Raum- und Fernbedienungsansichten oben eingebunden.

### Protokolle (22)

NEC, NEC2, NECext (16-Bit-Adresse), NEC42, NECx1, NECx2, Samsung32, Samsung36, RC5, RC5X, RC6, SIRC-12/15/20 (Sony), Kaseikyo, JVC, Sharp, Denon, Marantz, Pioneer, RCA, Thomson7. Flipper-Konverter mappen Flipper-Protokollnamen (NEC, NECext, NEC42, Samsung32, RC5, RC5X, RC6, SIRC/SIRC15/SIRC20, Kaseikyo, Pioneer, RCA) auf diese Encoder.

### Datenbank (Drift)

- Tabellen: `rooms`, `remotes`, `ir_keys`, `macros`, `macro_steps`, `sort_settings` (Fremdschlüssel mit `ON DELETE SET NULL`/`CASCADE`, `PRAGMA foreign_keys = ON`). Schema-Version 5: `remotes.grid_columns` (Default 4, gültig 2–12) und `remotes.key_spacing` (Default 10 dp, 0–24, gleichmäßiger Kachel-Abstand inkl. Außenrand in Editor + Remote-Ansicht) sowie `ir_keys.grid_row/grid_column/col_span/row_span/color_value/button_shape/free_x/free_y/free_w/free_h/show_label` für das freie WYSIWYG-Tastenlayout. **Migrations-Regel (unverhandelbar): Ein Upgrade darf niemals Tabellen löschen oder Daten zurücksetzen.** Gültig ist nur die idempotente „fehlende Spalten ergänzen“-Migration (`_addMissingColumns` in `app_database.dart`, prüft `PRAGMA table_info` je Spalte) – ein früherer Entwicklungsstand hat beim Schemawechsel Tabellen geleert und damit Nutzerdaten vernichtet; das darf nie wieder passieren. Die `.ultraremote`-Datei Version bleibt davon unberührt (Version 1, keine Altdateien – das ist ein anderes Thema als die lokale DB). Button-Formen (`IrButtonShape` in `ir_key.dart`): `rounded`, `rect`, `pill`, `circle`, `semi` (Halbkreis), `tri_up`/`tri_down`/`tri_left`/`tri_right` (Dreieck-Segmente), `diamond` (Raute), `wedge_up`/`wedge_down`/`wedge_left`/`wedge_right` (Sektoren). Alt-Kennungen `'triangle'`/`'wedge'` werden in `fromId` als `tri_up`/`wedge_up` gelesen.
- Sortierung: Scopes `home_rooms`, `home_remotes`, `room:<id>`; `sort_settings` speichert `sort_mode` (`az`, `za`, `custom`) und `custom_order` als JSON-Liste von IDs. `sortBySetting` sortiert in Dart.
- Datumsangaben in der DB sind lokale `DateTime`; im Export UTC-ISO-Strings.
- Wichtig: Spalten-/Zeilennamen sind englisch, Nutzertexte deutsch.

### Gerätekatalog

- `assets/catalog/flipper_irdb.db` (Schema in `catalog_schema.dart`): `meta`, `brands`, `devices`, `signals(id, device_id, name, canonical, format, code_json, position)`. Aktuell 843 Marken, 2.043 Geräte, 37.638 Signale; alle Signale lassen sich kodieren (per Test abgesichert).
- `CatalogLoader.open()` kopiert das Asset in `<AppSupport>/catalog/` und prüft dafür `catalogVersion`; nach Neuaufbau des Katalogs `CatalogSchema.catalogVersion` erhöhen.
- `CatalogRepository` (synchron, sqlite3, mit Caches): `getCategories` (alle 44 Kategorien deutsch übersetzt; Favoriten-Reihenfolge Fernseher, Soundbars, Lautsprecher, Projektoren, Blu-ray-Player, Streaming-Geräte, AV-Receiver, DVD-Player, Monitore, Klimaanlagen, Ventilatoren, Beleuchtung, CD-Player, TV-Receiver, Universal-Fernbedienungen, Kabelreceiver, danach alphabetisch, „Sonstiges“ zuletzt), `getBrands(category, search)` mit Marken-Alias-Zusammenlegung (Amazon+AmazonBasics→Amazon, alle Unknown-Schreibweisen→„Unbekannte Marke“, COTech/Co Tech, Silver Crest/SilverCrest; kanonische ID = kleinste brand_id, Gerätezählung summiert, Suche findet Alias-Schreibweisen), `getDevices` (liefert per IN-Liste alle Geräte einer Alias-Gruppe), `getSignals`, `getFinderButtons` (Pflicht-Tasten), `getTvPowerCodes` (alle Power-Codes je TV-Marke, s. TV-Killer), `getStats`.
- Signal-Finder: `SignalFinderState.category` startet mit `null` („Alle Kategorien“). Geräteart-Auswahl ist ein kompaktes 44-dp-Feld (OutlinedButton + MenuAnchor, „Geräteart: Label (Anzahl)“) statt eines großen Dropdowns; Menü-Einträge sind 42 dp hoch mit kleinem Kategorie-Icon links (Zuordnung `_categoryIcons` im Finder-Screen, alle 44 Slugs, Fallback `category_outlined`; dasselbe Icon im geschlossenen Feld und in den Menü-Einträgen). Der große Erklärungs-Header ist ersetzt durch ein einzelnes Info-Icon in der Zählerzeile, das den Text als kleines Anker-Popup zeigt (kein Bottom-Sheet). Markenlisten-Zeilen sind zweizeilig und 56 dp hoch (Name fett oben, Gerätezahl als zweite Zeile, 36-dp-Markenbox `BrandMark`; offline SimpleIcons-Logo, wenn verfügbar, sonst Initialen mit farbigem Hintergrund). Sortierung der Markenliste lokal im Screen (`PopularBrandSortMode` aus `tv_killer_providers.dart`, Tier-Quelle `popularTvBrandManufacturerTiers`; Standard Herstellergröße: Tier ↑, Anzahl ↓, Name ↑; dazu A–Z/Z–A/Anzahl auf/ab).

### TV-Killer

- `tv_kill_data.dart` wird aus `BrandContainer.kt` (42sk/tvkill) generiert: 16 Marken, 17 Power-Muster in Mikrosekunden (Umrechnung `Wert * 1e6 / Frequenz` wie in `Pattern.java`).
- `CatalogRepository.getTvPowerCodes()` liefert alle Power-Signale der TV-Marken (plus kuratierte Marken) aus **allen** Geräte-Kategorien, inklusive Namensvarianten ohne kanonische Funktion (`poweron`, `poweroff`, `on`, `off`, `standby`); mehrere Codes je Marke sind gewollt. `TvKillerCatalog.build(...)` kombiniert kuratierte tvkill-Muster (zuerst) mit allen Katalog-Codes der Marke und dedupliziert nach dem kompilierten Signal (Frequenz + Pattern, Fallback normalisiertes JSON) – die Anzeige-Zahl ist `brand.codes.length` nach der Deduplizierung.
- `TvKillerRunner` sendet Codes mit Intervall/Wiederholung, überspringt fehlerhafte Codes; `TvKillerController` hält den Lauf unabhängig vom Bildschirm am Laufen.
- Marken-Modus: Die 12 „Beliebten Marken“ (Hisense, Kendo, LG, NEC, Panasonic, Philips, Samsung, Sharp, Sony, TCL, Toshiba, Xiaomi) stehen als Abschnitts-Header in **einer** großen, kompakten Liste (zwei Spalten, `_BrandTile` mit Checkbox links und Power-Code-Anzahl als Subtitle, kein rechtes Häkchen), gefolgt von allen übrigen Marken in derselben Liste. Die komplette Seite scrollt als **ein** `CustomScrollView` (Modus-Karte, Kartenkopf mit Suche/Aktionen, beide Markenabschnitte als lazy `SliverList`s) – Modus und Suche wandern beim Scrollen mit aus dem Bild, es gibt keinen internen Karten-Scrollbereich mehr. Optisch bleibt die Auswahl eine zusammenhängende Karte über einen `DecoratedSliver` (Border/Card-Farbe aus dem Theme, Radius 20 oben/unten) um die `SliverMainAxisGroup`. Die Auswahl-Zusammenfassung „X Marken ausgewählt · Y Power-Codes“ steht dagegen in der persistenten Leiste über dem Start-Button (rot bei 0). Standard-Sortierung der Beliebten Marken ist die Herstellergröße (`manufacturerTier` in `tv_killer_providers.dart`: Samsung allein vorn; LG/Hisense/TCL, Xiaomi/Sony/Philips sowie Panasonic/Sharp/Toshiba als etwa gleich große Tiers – innerhalb eines Tiers entscheidet die höhere Power-Code-Zahl, dann der Name). Über ein Sortiermenü am Abschnitts-Header umschaltbar auf A–Z, Z–A, Anzahl auf-/absteigend (`PopularBrandSortMode` + `sortPopularTvBrands`, State lokal im Screen). Das Menü ist ein `MenuAnchor` mit `MenuStyle(alignment: AlignmentDirectional.bottomEnd)`, `alignmentOffset: Offset(-288, 0)` und `maximumSize: Size(304, double.infinity)` (Menübreite 304 dp, rechte Kante 16 dp vom Bildschirmrand – reines `-16` würde von der Framework-Klemmung wirkungslos auf den Rand gelegt) und ohne `initialValue`/`selected`-Anchoring (kein `PopupMenuButton` mit `initialValue` – das schiebt die gewählte Zeile über den Button und lässt das Menü je nach Auswahl springen); Anzeige: kompakter TextButton mit Icon + aktuellem Label und Tooltip „Sortierung der beliebten Marken“, Häkchen nur visuell vor der Auswahl. Provider: `popularTvBrandsProvider`; Marken ohne Katalog-Code werden deaktiviert angezeigt.
- Sende-Reihenfolge ist Round-Robin über die Marken (`interleaveTvKillerBrands` in `tv_killer_catalog.dart`): erst der 1. Code jeder Marke, dann der 2. usw. – so werden möglichst schnell möglichst viele verschiedene Geräte getroffen statt alle Codes einer Marke am Stück zu senden. Gilt für Universal (`universalCodes`) und Marken-Modus (`plannedTvKillerCodes`).
- Persistente Steuerleiste unten (nur intrinsische Inhaltshöhe, morphend; bei offener Tastatur `viewInsets.bottom > 80` wird sie im Idle per `AnimatedSize` auf Höhe 0 ausgeblendet und macht Platz, laufend bleibt sie sichtbar): Intervall-Slider im Material-3-Design (16dp-Pill-Track, schmaler vertikaler Thumb-Balken 4×44dp, runde Value-Bubble, Endpunkt-Stop-Indikatoren, Lücke zwischen aktivem Track und Thumb; inaktiver Track in `onSurfaceVariant`-Grau mit sichtbarem Kontrast zum Leisten-Hintergrund; Bereich 200–2000 ms) mit kurzem Info-„i“: kleines Anker-Popup direkt am Icon (kein Bottom-Sheet) mit fetter Zeile „Pause zwischen 2 Power-Signalen“ und normaler Erklärzeile darunter. `formatDurationMs` zeigt immer Sekunden (0,2 s … 2 s), ganze Sekunden ohne „,0“ („1 s“). Der Intervall-Bereich ist nur manuell per Pfeil-Icon `keyboard_arrow_up/down` in der Intervall-Zeile ein-/ausklappbar (`_intervalExpanded`, lokaler State) – KEIN Auto-Einklappen nach `onChangeEnd`: Nach dem Auswählen bleibt er ausgeklappt. Großer Start-Button plus Repeat-Button als eckig-abgerundeter `FilledButton.tonal` nur mit Icon (Tooltip „Wiederholen“/„Wiederholen aktiv“) – beide Buttons 52 dp hoch mit Radius 20. Über dem Start-Button steht die Auswahl-Zusammenfassung (Marken-Modus) bzw. Code-/Markenzahl (Universal). Morph ohne Sprung: genau EIN `AnimatedSize` (300 ms) um den `AnimatedSwitcher`; im `layoutBuilder` (`StackFit.loose`, ausgehende Kinder als `Positioned`) bestimmt nur das aktuelle Kind die Höhe (kein Leerraum nach dem Stopp); die Hintergrundfarbe läuft per `TweenAnimationBuilder` separat mit. Im Laufzustand zeigt die Leiste Status und roten Stopp-Button; nach dem Stopp morpht sie zurück in den Startzustand – keine Ergebnis-Karte („gestoppt“/„Erneut starten“ gibt es nicht mehr). Statuszeile: `TvKillerCode.statusLine` = „(Modellname) · Quelle: (Quelle)“ (z. B. „Samsung AR13TYHZC WKN · Quelle: Datenbank“; kuratiert nur „Quelle: TV-Kill“) – kein „Power“-Präfix. Seitenstruktur: `Column` mit `IrHardwareBanner`, `Expanded`-Inhalt, Leiste. Universal-Inhalt ist eine scrollbare `ListView`; der Marken-Modus ist EIN `CustomScrollView` (Modus-Karte + Kartenkopf + beide Marken-Sliverlisten), sodass die gesamte Seite mitscrollt.
- Universal-Modus sendet immer ALLES (kuratierte tvkill-Muster + alle Datenbank-Power-Codes aller Marken, dedupliziert) – keinen Schalter für Datenbank-Codes mehr (`tvKillerIncludeCatalog` entfernt). Intervall-Standard ist die schnellste Stufe (200 ms); der Slider lässt langsamere Intervalle weiterhin zu.

### Smart-Fernbedienungen (Android TV / Google TV, Roku, LG, Samsung, Sony, Philips, Panasonic, Kodi, Jellyfin, Plex, VLC, Sonos, AVRs)

- **Entscheidung (Dependencies/Transport):** Kein gRPC/Protoc-Generator und kein veraltetes TV-Remote-Paket. Das Android-TV-Protokoll v2 ist längenpräfixiertes Protobuf über TLS (kein gRPC) – umgesetzt als schlanker handgeschriebener Codec (`protobuf_codec.dart`: Varint + length-delimited, `PbFrameDecoder` puffert Teilnachrichten) auf `SecureSocket` (dart:io, `SecurityContext` mit Client-Zertifikat, `onBadCertificate` akzeptiert die selbstsignierten TV-Zertifikate – die Bindung entsteht über das PIN-Secret). Discovery per `multicast_dns` (reines Dart; `CHANGE_WIFI_MULTICAST_STATE` + native Multicast-Sperre über `MainActivity.kt`), Zertifikate per `basic_utils` (RSA 2048/SHA-256), Schlüssel im `flutter_secure_storage`, Geräte-Metadaten in `shared_preferences` (bewusst **kein** Drift-Schemawechsel).
- **Discovery/Pairing:** mDNS `_androidtvremote2._tcp` (Remote-Port 6466, Pairing 6467) plus `_googlecast._tcp` nur als Anzeige-/Status-Hinweis (keine Cast-Session in v1). Polo-Handshake (`OuterMessage`: PairingRequest → Options → Configuration → Secret → SecretAck); Secret = SHA-256(clientModulus‖clientExponent‖serverModulus‖serverExponent‖Code-Bytes ab Byte 1), erstes Byte muss mit dem 6-stelligen Hex-Code vom TV übereinstimmen (`AndroidTvPairingService`, Zustände idle/connecting/waitingForCode/verifying/paired/failed, je Schritt 10–15 s Timeout). Server-RSA-Zahlen werden minimal aus der DER-SubjectPublicKeyInfo gelesen (`parseRsaPublicNumbersFromCertificateDer`).
- **Session:** Die TV-Nachricht `remote_configure` wird mit Feature-Bits PING|KEY|IME|POWER|VOLUME|APP_LINK (615, **ohne VOICE**) und eigener Geräteinfo beantwortet, `remote_set_active` gespiegelt, `remote_ping_request` beantwortet, `remote_start` schaltet auf verbunden. `remote_ime_key_inject` liefert App-Label/-Paket (+ IME-Zähler), `remote_ime_show_request` den Textfeld-Status – daraus entsteht `MediaInfo` für die Now-Playing-Leiste (leer = keine Leiste). Tasten als `remote_key_inject` (SHORT bzw. START/END_LONG), Text als `remote_ime_batch_edit` an der Cursorposition.
- **Schnittstelle:** `DeviceRemoteAdapter` (connect/disconnect/sendKey/sendText, Media-/Verbindungs-Streams, `RemoteCapabilities` mit Dpad/Touchpad/Tastatur/Volume/Kanäle/Power/Wake-on-LAN/NowPlaying/Wiedergabe/App-Start/diskrete Eingänge) trennt `IrRemoteAdapter` (mappt `RemoteKey` über `ButtonNaming.canonicalFor` auf die hinterlegten IR-Codes, Text schlägt ehrlich fehl) strikt von den Netzwerk-Adaptern. Transport ist injizierbar (`LanByteTransport`/`SmartHttpClient`/`LanWebSocket` + Fakes für Tests). Weitere Adapter (alle lokal, ohne Bridge): Roku (ECP), Kodi (JSON-RPC), Jellyfin/Plex (REST), VLC (HTTP), LG webOS + Samsung Tizen (WebSocket mit client-key-/Token-Pairing), Sony BRAVIA (JSON-RPC + IRCC-SOAP, PSK), Philips JointSpace (PUT-API), Panasonic VIERA (LAN-SOAP), Sonos (UPnP-SOAP), Denon/Marantz (HTTP), Yamaha (YNCA-TCP), Onkyo (eISCP-TCP). Routing über `createSmartAdapter` nach `LanDeviceType`; Wake-on-LAN als Magic-Packet-Helfer (`wake_on_lan.dart`). Discovery: mDNS + SSDP (mit Gerätebeschreibungs-Klassifikation) kombiniert, Port-Scan als Fallback (`PortScanLanDiscoveryService`).
- **Oberfläche (`lan_remote_screen.dart`, nur Smart):** Google-TV-Stil in Material You/AMOLED: Schließen-Button links, zweigeteilte Geräte-/Raum-Pill (TV-Icon + Name, Chevron) mit Menü „Gerät auswählen“ / „Verbindung trennen“ / Swipe- vs. D-Pad-Steuerung (Häkchen an der aktiven), Power rechts. Mitte wahlweise großes Touchpad (Wischen löst ab 56 dp in die dominante Richtung eine D-Pad-Taste mit Haptik aus, Tippen = OK, mit Punkt-Mitte und Hinweistext) oder D-Pad-Kreis (Chevrons außen, OK-Kreis mittig). Unten Zurück/Home/Mikrofon, darunter Stumm/Leiser/Lauter (langes Drücken wiederholt); Tastatur-Button (im Steuerbereich) öffnet die Texteingabe – schlägt die IME-Injektion fehl, wird als Fallback Enter (Select) gesendet und ehrlich gemeldet. Mikrofon nutzt lokale Spracherkennung (`LanSpeechService`/`speech_to_text`): Text wird kurz als Chip angezeigt und als Text gesendet; ohne Erkennung/Erlaubnis deutsche Meldung, kein Fake-Assistant-Strom und kein Voice-Streaming an den TV.
- **Räume:** `LanDevice.roomId` (in `shared_preferences`) ordnet Smart-Geräte Räumen zu; die Raumansicht zeigt sie als eigenen Abschnitt „Smart-Fernbedienung“ neben den IR-Fernbedienungen (Hybrid-Räume). Einstieg über das „Fernbedienung hinzufügen“-Sheet (Abschnitte „IR-Fernbedienung · offline“ und „Smart-Fernbedienung“, `/lan`), Fernbedienung unter `/lan/:deviceId` (Root-Navigator).

### Import-Erkennung und Geräteauswahl

- `ImportDetector.detect(...)` (`backend/exchange/import_detector.dart`) erkennt das Format einer Datei intelligent und liefert `DetectedImport { format, ultraRemotePackage, iodnRemotes, flipperFile, errorMessage }`: JSON mit `schema: "irblaster.backup"` → iodn-Backup, JSON mit `format: "ultraremote"` → Ultra Remote, Text mit `Filetype: IR signals file` → Flipper; sonst `unknown` mit deutscher Meldung. Der Detektor wirft nie.
- `IodnImporter` (`iodn_importer.dart`) konvertiert iodn-Backups: NEC-Hex und Legacy-`code` werden als Roh-Pattern mit Referenz-Timing (38222 Hz, 9000/4500, MSB-first, Pad 108800) übernommen; Samsung32/RCA u. a. als Protokoll-Codes (vorher validiert); Rohdaten als Raw-Codes. Button-Labels aus `image`/Icon-Codepoints, neue UUIDs, Reihenfolge aus `gridLayout.cells`. iodn-Makros werden nicht importiert, nur gezählt (`skippedMacros`). Ungültige Buttons werden übersprungen und gezählt, statt den Import abzubrechen. Verifiziert an `irblaster_backup_1797732941516.json`: 8 Fernbedienungen, 136 Tasten (NEC/Samsung32/RCA38/Raw/Legacy), 0 übersprungen.
- Vor jedem Geräte-Import (Ultra Remote wie iodn) zeigt `ImportDeviceSelectionDialog` alle erkannten Geräte mit Checkboxen, Startauswahl = alle, plus „Alle auswählen“/„Alle abwählen“ und „Importieren (N)“. Danach läuft der bestehende Vorschau-/Kopie-Flow (`UltraRemoteService.importPackage` mit `selectedRemoteIds` bzw. `importRemotes` für iodn-Remotes). Flipper behält seine eigene Vorschau. Auch eingehende Datei-Intents (`app_shell.dart`) laufen über denselben Smart-Flow (`showDetectedImportDialog`); Fehler der Kette werden dort als InfoDialog gezeigt statt durchzuschlagen.
- Exchange-Screen hat nur noch zwei Einstiege: einen Export-Button (Bottom-Sheet-Auswahl „Vollständiges Backup“ / „Einzelne Geräte“, danach schließt sich der Export-Popup-Dialog aus `dialogs/export_dialog.dart` mit Geräteauswahl (Start: nichts ausgewählt, Opt-in) und Teilen/Speichern-Aktionen direkt im Popup; der Dialog führt nichts aus, der Screen führt Share/Save mit dem Auswahl-Snapshot aus) und einen Import-Button (Datei wählen → `showDetectedImportDialog`). `_busy` wird in einem äußeren `finally` zurückgesetzt; die Geräteauswahl wird als Snapshot kopiert, bevor exportiert wird. Die Karten auf der Austauschseite sind textarm (nur Kurzzeile + Button, kein Tipp-Absatz).

### `.ultraremote`-Format

JSON: `format: "ultraremote"`, `version: 1` (es wird nur Version 1 gelesen; andere Versionen werden mit deutscher Meldung abgelehnt – keine Altformat-Kompatibilität, da die App noch nicht veröffentlicht ist), `app: "Ultra Remote"`, `exportedAt`, `scope: "full" | "selection"`, `rooms`, `remotes` (mit `gridColumns` und `keys`, jede mit `code` sowie `gridRow/gridColumn/colSpan/rowSpan/colorValue/buttonShape/freeX/freeY/freeW/freeH/showLabel`), `macros` (mit `steps` inkl. `delayMsAfter`). Export mit `includeLayout: false` lässt alle Layoutfelder inkl. `buttonShape` und Freiform weg (einfacher Export für Empfänger ohne Layout); im Export-Popup per Schalter „Eigenes Layout mit exportieren“ wählbar. Decoder wirft `UltraRemoteFormatException` mit deutschen Meldungen. Import ist Upsert per ID (nichts wird gelöscht); `asCopy: true` vergibt für Fernbedienungen neue IDs und hängt „ (Kopie)“ an. Dateiendung `.ultraremote`, MIME-Typ `application/x-ultraremote`. Flipper-Export: `FlipperSignalConverter.remoteToIrFileContent(remote)` erzeugt eine `.ir`-Datei in Raster-Reihenfolge (Icons werden nie Namen – immer der Text/Fallback der Taste, max. 24 Zeichen; nicht umwandelbare Tasten werden übersprungen und gezählt); Einstieg im Aktionsmenü der Remote-Ansicht („Als Flipper-.ir exportieren“).

### Widget-Tests (wichtig!)

- `test/widget/app_smoke_test.dart` nutzt `runAppTest(...)` mit echtem In-Memory-Drift, echter Katalogdatei und gemockten Platform-Channels (`IrTransmitter.channelName`, `FileIntentChannel.channelName`).
- **Aufräum-Reihenfolge ist Pflicht:** erst `tester.pumpWidget(const SizedBox.shrink())`, dann `tester.pump()` (Drift-Stream-Timer abarbeiten), dann `db.close()` starten, `tester.pump(50ms)`, Close abwarten, `tester.pump()`. Sonst bleiben FakeAsync-Timer hängen und der Testprozess blockiert. Das steckt bereits in `runAppTest`; neue Tests sollten es verwenden.
- Aufräumen muss im Test-Body (FakeAsync-Zone) passieren, nicht in `addTearDown`.
- Dialog-Overflow/Hänger vermeiden: In `AlertDialog`-Inhalten KEINE `shrinkWrap`-`ListView` in einem `Flexible` der `Column(mainAxisSize: min)` – der material_ui-`AlertDialog` fragt intrinsische Maße ab (`IntrinsicWidth`), der `RenderShrinkWrappingViewport` liefert keine und wirft im Debug-Build eine Layout-Ausnahme, sodass der Dialog nie erscheint und das `showDialog`-Future nie endet (App wirkt eingefroren). Stattdessen: feste `SizedBox`-Breite (z. B. 440) + feste Listenhöhe (aus Gerätezahl/Screen-Höhe, gedeckelt) + `scrollable: true` als Sicherheitsnetz (Muster `_ImportDeviceSelectionDialog`). Aktionszeilen mit mehreren Buttons + Zählertext als `Wrap`/`Flexible` bauen, nie als starre `Row` mit `Spacer`. Lange Dialoginhalte dagegen in `SingleChildScrollView` (sicher, siehe übrige Dialoge).

## 6. Konventionen & Stolperfallen

- Material-Import immer `package:material_ui/material_ui.dart`; Theme-Typen heißen dort z. B. `CardThemeData`, `DialogThemeData`.
- Riverpod 3: `AsyncValue.value` ist nullable (`valueOrNull` gibt es nicht mehr); `AsyncNotifier` hat bereits eine Methode `update` – eigene Methoden anders nennen (hier `apply`). Für Familien mit Argumenten funktionale Provider (`.family`) nutzen; zustandsbehaftete Controller sind einfache `Notifier`, die ihre Parameter in Methoden erhalten.
- `ReorderableListView`: `onReorderItem` verwenden (nicht das veraltete `onReorder`; `newIndex` ist bereits angepasst).
- `DropdownButtonFormField`: immer `isExpanded: true` und lange Einträge in `Flexible`/ellipsiert, sonst Überläufe (besonders mit Testschrift Ahem).
- Null-aware Elemente sind aktiv (`?trailing`, `'title': ?title`) – der Analyzer bevorzugt sie.
- Datei-Kodierung: PowerShell 5.1 ist hier OEM-codiert; deutsche Texte in Dateien mit dem Write/Edit-Tool schreiben, nicht per Shell-Heredoc. `Get-Content` ohne `-Encoding UTF8` zeigt Umlaute falsch an, die Dateien sind aber UTF-8.
- Haptik: `Haptics.tap()/press()/heavy()` (berücksichtigt die Einstellung `hapticsEnabled`).
- Fehlermeldungen für Nutzer auf Deutsch und konkret; `IrValidationException`, `FlipperParseException`, `UltraRemoteFormatException`, `IrTransmissionException` tragen deutsche Meldungen.
- Icons: Schlüssel → `IconData` in `frontend/utils/icon_catalog.dart` (Räume 47, Geräte 42, Tasten 79, Makros 36; bestehende Keys sind stabil und dürfen nicht umbenannt werden) plus Gesamtliste `IconCatalog.allIcons` (8959 Einträge: kuratierte Listen + alle 8825 Material-Icons aus `utils/all_material_icons.dart`, generiert per `tool/generate_material_icons.dart` aus dem Pub-Cache; kuratierte Keys haben Vorrang). Alle Icon-Dialoge nutzen `allIcons`. `IconPickerGrid` (`widgets/icon_picker.dart`) ist ein scrollbares Grid mit begrenzter Höhe (Parameter `maxHeight`, Default 240 dp; Zellen ~48 dp) statt `Wrap`, mit Suchfeld („Symbol suchen“, Parameter `showSearch`). Startbildschirm-FABs: zwei gleich große Extended-Buttons („+ Ordner“ mit `Icons.create_new_folder_outlined`, „+ Fernbedienung“ mit `Icons.settings_remote`).
- WYSIWYG-Remote-Editor (`remote_editor_screen.dart` + `widgets/remote_layout_editor.dart`): Die Seite „Tasten verwalten“ ist FULLSCREEN und enthält nur Tasten (kein Details-Formular – Details werden weiterhin über den Dialog „Details bearbeiten“ gepflegt). Canvas zeigt das echte Raster (`device.gridColumns` 2–12 per Slider, `gridRow/gridColumn/colSpan/rowSpan` je Taste) auf einem feinen zweistufigen Hintergrundraster (Minor-Linien alle ¼ Zelle, Major-Linien je Zelle, per `CustomPaint` nur im Editor, alle Farben aus dem ColorScheme – Material 3 statt Blueprint-Optik). Die Drop-Vorschau rastet in halben Zellen ein, gespeichert wird die nächstgelegene ganze Zelle (Datenmodell bleibt ganzzahlig). Schlanke M3-Werkzeugleiste oben: Spalten-Slider ein-/ausklappen (`AnimatedSize`), Rückgängig/Wiederholen (Snapshot-History im Screen-State, max. 50, gilt für alle Editor-Mutationen), Plus und Fertig (schließt nur, Autosave). Kein Farb- oder D-Pad-Button mehr in der Leiste (Farbe nur im Panel; D-Pad wird manuell gebaut). Ziehen per Long-Press-Drag mit Home-Screen-Verdrängung (überlappende Nachbarn weichen in Leserichtung in freie Zellen, `resolveKeyLayout`, Geister-Vorschau der Verdrängten), Resize per Zwei-Finger-Pinch irgendwo im Canvas (Pointer-Tracking per `Listener`; die gewählte Taste skaliert horizontal/vertikal ab ihrer linken/oberen Kante, Speichern bei Gestenende) UND per Größen-Steppern im Auswahl-Panel (1 Schritt = 1 Punkt = 0,25 Raster-Einheiten, Anzeige ×4 in Punkten). Speicherung per `updateKeyLayout` beim Loslassen (Autosave). Alles ist Autosave – kein globaler Speichern-Button mehr. Auswahl-Panel je Taste: Text (immer nicht-leer; Fallback aus Icon-Label/ButtonNaming, sonst „Taste“), Icon (öffnet die Fullscreen-Symbolseite), Farbe (Presets + RGB-Picker, `colorValue`), Form (`buttonShape`-Auswahl mit 13 Formen inkl. richtungstreuer Dreieck-/Sektor-Icons per Rotation), Signal bearbeiten, Löschen/Duplizieren. Die Remote-Ansicht (`remote_screen.dart`) rendert dasselbe Raster (eigener SliverGrid-Delegate mit Spans, Alt-Daten-Fallback, Farbe mit Luminanz-Text/Icon, Formen über ShapeBorders in `ir_button_tile.dart`).
- Symbolauswahl ist FULLSCREEN (`screens/shared/icon_picker_screen.dart`, `showIconPickerPage`): AppBar mit X, Suchfeld ohne Auto-Fokus direkt darunter, lazy Grid füllt den Rest der Seite und bleibt bei geöffneter Tastatur über ihr sichtbar (Scaffold-Resize). Abbruch ist über `IconPickerResult.cancelled` klar von „Kein Symbol“ (key=null bei allowNone) getrennt. Alle Dialoge (Raum, Fernbedienung, Signal, Makro, Editor-Panel) zeigen nur eine kompakte `IconSelectionRow` (40-dp-Vorschau + Label + „Ändern“-Button mit Tooltip „Symbol ändern“) und öffnen diese Seite. Das Inline-`IconPickerGrid` bleibt für kompakte Einbettungen erhalten.
- Raum-Dialog fokussiert das Namensfeld beim Bearbeiten NICHT automatisch (kein `autofocus` im `room_dialog.dart` – sonst öffnet sich die Tastatur auch, wenn man nur Farbe/Icon ändern will).
- Eigene Farben: `showColorPickerDialog` (`widgets/color_picker.dart`) mit RGB-Slidern (0–255, 255 Teilungen), HEX-Eingabe mit deutscher Validierung und großer Farb-Vorschau; im Raum-Dialog als zusätzlicher Punkt neben den Presets (Ergebnis bleibt ARGB-int `colorValue`, eigene Farben werden vorbefüllt und bleiben auswählbar). Presets leben in `room_dialog.dart` (`kRoomColorChoices`).
- Einstellungen/„Über“-UI: keine Lizenzhinweise und keine technischen Begriffe wie `ConsumerIrManager` in der Oberfläche. Datenquellen als Zeilen „Quelle • Anzahl“ (Flipper-IRDB, android-ir-blaster, tvkill) unter „Über“; Hardware-Status schlicht „IR-Blaster vorhanden/nicht vorhanden“ und „IR-Empfänger vorhanden/nicht vorhanden“, Sendefrequenzen als Chips (`formatCarrierRange` in `backend/util/formatting.dart`). Die Karte „Daten & Backup“ enthält nur „Import, Export & Teilen“ (keine Gerätedatenbank mehr).
- `AppDatabase.defaults()` nutzt `driftDatabase(name: 'ultra_remote')`.

## 7. Build-, Analyse- und Testbefehle

Flutter liegt auf diesem Rechner nicht im PATH:

```powershell
$flutter = "C:\Users\whosaidtim\flutter\bin\flutter.bat"
$dart = "C:\Users\whosaidtim\flutter\bin\dart.bat"
$env:JAVA_HOME = "C:\Users\whosaidtim\jdk21"

& $flutter pub get
& $flutter analyze
& $flutter test
& $flutter build apk --debug
```

- Android SDK: `C:\Users\whosaidtim\Android\Sdk` (Platform 36, Build-Tools 36.0.0, Platform-Tools, NDK 28.2.13676358, CMake 3.22.1); JDK 21: `C:\Users\whosaidtim\jdk21` (per `flutter config` hinterlegt).
- APK-Ausgabe: `build/app/outputs/flutter-apk/app-debug.apk`.
- Drift-Code generieren: `& $dart run build_runner build` (in Flutter 3.50 gibt es kein `--delete-conflicting-outputs` mehr).
- Katalog neu erzeugen: `& $dart run tool/build_catalog.dart <pfad-zur-Flipper-IRDB>`; danach `CatalogSchema.catalogVersion` erhöhen.
- TV-Killer-Daten neu erzeugen: `python tool/build_tvkill_data.py <pfad-zu-tvkill>`.
- Bei hängenden Testläufen in PowerShell: `flutter test` mit `Start-Process` und Log-Datei starten; `flutter_tester`-Prozesse bei Bedarf beenden.

## 8. Referenzen (lokale Arbeitskopien nicht im Repo)

- `iodn/android-ir-blaster` (GPL-3.0): Protokoll-Zeitdiagramme (`lib/ir/protocols/*.dart`), `pronto_hex.dart`.
- `42sk/tvkill` (GPL-3.0): `BrandContainer.kt`, `Pattern.java` – Marken, Power-/Mute-Muster, Umrechnung.
- `flipperdevices/flipperzero-firmware`: `lib/infrared/encoder_decoder/*` – Timings und Bitreihenfolgen für NEC/NECext/NEC42, Samsung32, RC5/RC5X, RC6, SIRC, Kaseikyo, RCA, Pioneer.
- `Lucaslhm/Flipper-IRDB` (CC0-1.0): 2.057 `.ir`-Dateien (2.043 Geräte nach Bereinigung), Quelle des Katalogs.

## 9. Aktueller Stand

- [x] Projektgrundgerüst, Abhängigkeiten, Android-Konfiguration (App-ID, Label, TRANSMIT_IR), Lizenz, Dokumentation
- [x] IR-Encoder (22 Protokolle), Pronto-Hex, Raw-Timings, Encoder-Registry
- [x] Datenbank & Repositories (Räume, Fernbedienungen, Tasten, Makros, Sortierung)
- [x] Flipper-`.ir`-Parser, Konverter und Importer
- [x] `.ultraremote`-Codec und Import-/Export-Service
- [x] Gerätekatalog aus Flipper-IRDB (`tool/build_catalog.dart`, `assets/catalog/flipper_irdb.db`, `CatalogRepository`, `CatalogLoader`)
- [x] Makro-Engine, TV-Killer-Daten/-Katalog/-Runner, AppSettings + SettingsRepository
- [x] Natives Android: IR-Blaster-Kanal, Datei-Intent-Kanal, Manifest-Filter, FileProvider
- [x] Theme, Dynamic Colors, Router, App-Shell (4 Tabs) inkl. Makros-Button oben rechts auf dem Startbildschirm und Empfang eingehender `.ultraremote`-Dateien
- [x] Startbildschirm, Räume, Favoriten, Sortierung (A–Z, Z–A, Drag & Drop, persistent)
- [x] Fernbedienungs-Ansicht (WYSIWYG-Raster mit Layout/Farben) & WYSIWYG-Editor (Ziehen mit Verdrängung, Resize Breite/Höhe, Text/Icon/Farbe je Taste, Fallback-Text), Signal-Editor mit Validierung und „Signal testen“
- [x] Makros (Übersicht, Editor, Ausführung mit Fortschritt/Stopp)
- [x] Signal-Finder mit Pflicht-Testtasten, Übernahme als Fernbedienung, kompaktem Geräteart-Feld (Default: Alle Kategorien, Favoriten oben), übersetzten Kategorien, zusammengeführten Marken (u. a. Amazon/AmazonBasics) und Sortierung nach Herstellergröße/A–Z/Z–A/Anzahl
- [x] Import/Export/Teilen (`.ultraremote`, IR-Blaster-Backup und Flipper-`.ir` über einen Smart-Import-Button mit Geräteauswahl; Export über einen Button mit Auswahl komplett/einzelne Geräte)
- [x] TV-Killer-Modus (Universal/Marken, Intervall, Wiederholung, Fortschritt, Stopp)
- [x] Smart-Fernbedienungen für Android TV/Google TV, Roku, LG, Samsung, Sony, Philips, Panasonic, Kodi, Jellyfin, Plex, VLC, Sonos und AV-Receiver (lokal, ohne Bridge; Capability-basierte Oberfläche, SSDP-/Port-Scan-Discovery, Wake-on-LAN): mDNS-Suche, TLS-Kopplung mit 6-stelligem Code, Geräte-Pill mit Swipe-/D-Pad-Umschalter, Touchpad und D-Pad-Kreis, Zurück/Home/Mikrofon, Stumm/Lautstärke, Texteingabe mit Enter-Fallback, lokale Spracherkennung, Now-Playing-Leiste nur bei Daten, Raumzuordnung (Hybrid-Räume)
- [x] Einstellungen: Darstellung (Theme, Dynamic Colors, Akzentfarben, Haptik), Daten & Backup (nur Import/Export/Teilen) und Über (Version 1.2, Datenquellen mit Anzahl je Zeile, IR-Hardware mit IR-Blaster/IR-Empfänger-Status und Sendefrequenz-Chips); Cards kompakt mit symmetrischen, gleichmäßigen Abständen (Padding 16/12, Listen mit minTileHeight 52/minVerticalPadding 4, Divider gleichmäßig mit 12 dp)
- [x] Tests: 226 Tests (Backend inkl. Smart-Protokoll/Pairing/aller Plattform-Adapter/Factory/Discovery, Plattform, Formatierung, Widget-Tests inkl. Smart-Fernbedienung) grün; `flutter analyze` ohne Befunde
- [x] Debug-APK erfolgreich gebaut (`flutter build apk --debug`); Release 1.2 als signierte Release-APK gebaut und als GitHub-Release veröffentlicht

### Mögliche nächste Schritte

- Gerätetest auf echter Hardware (Xiaomi 17 Ultra) inkl. echter IR-Ausgabe und Intent-Flows (Datei antippen/teilen).
- Feinschliff: App-Icon, Screenshots im README, ggf. Import weiterer Katalog-Kategorien oder LCD-/Repeat-Feinheiten.
- Weitere Protokolle (z. B. RCMM, NEC42ext) bei Bedarf ergänzen.
