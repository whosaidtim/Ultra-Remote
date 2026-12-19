# agents.md – Leitfaden für KI-Agenten

Diese Datei beschreibt alles Wichtige rund um **Ultra Remote** für KI-Agenten und Mitwirkende: Aufbau, Konventionen, Befehle und Struktur. Sie wird bei jeder strukturellen Änderung aktualisiert.

## 1. Projektüberblick

- **App:** Ultra Remote – universelle IR-Blaster-Fernbedienung für Android
- **Flutter-Projektname:** `ultra_remote`
- **Android-App-ID / Namespace:** `de.whosaidtim.ultraremote`
- **Mindest-Android-Version:** API 24 (Android 7.0), Ziel-API 36
- **Repository:** `https://github.com/whosaidtim/Ultra-Remote` (privat, Branch `main`)
- **Lizenz:** GPL-3.0 (`LICENSE`). Übernahmen aus `iodn/android-ir-blaster` und `42sk/tvkill` (beide GPL-3.0) sind erlaubt; Flipper-IRDB ist CC0-1.0.
- **Sprache:** Deutsch ist verbindlich – UI-Texte, Dokumentation, Code-Kommentare und Commit-Messages immer auf Deutsch mit echten Umlauten (ä, ö, ü, ß), niemals `ae`/`oe`/`ue`/`ss` als Ersatz. Bezeichner im Code (Klassen, Methoden, Variablen) bleiben englisch, wie in Dart/Flutter üblich.

## 2. Arbeitsregeln

1. Jeder Arbeitsschritt wird einzeln, sauber und auf Deutsch (mit Umlauten) committet und gepusht (`git push`).
2. Bei unklaren Anforderungen oder architektonischen Fragen wird nachgefragt, statt zu raten.
3. `agents.md` wird bei strukturellen Änderungen laufend aktualisiert.
4. Vor jedem Commit: `flutter analyze` und betroffene Tests grün.
5. Keine Geheimnisse oder großen temporären Dateien ins Repository aufnehmen (Flipper-IRDB selbst wird nicht eingecheckt, nur die erzeugte Katalogdatenbank).

## 3. Technologie-Entscheidungen

| Thema | Entscheidung |
| --- | --- |
| UI-Toolkit | `material_ui` (Material 3, eigenständiges Flutter-Paket; `package:flutter/material.dart` ist in Flutter 3.50 veraltet) |
| Dynamic Colors | `dynamic_color` (Material You, Android 12+), Fallback-Theme mit Seed-Farbe |
| State Management | `flutter_riverpod` (ohne Code-Generierung: `Notifier`, `AsyncNotifier`, `Provider`, `FutureProvider`, `StreamProvider`) |
| Navigation | `go_router` mit `StatefulShellRoute.indexedStack` für die fünf Haupt-Tabs |
| Lokale Datenbank | `drift` + `drift_flutter` (SQLite, reaktive Queries), Codegenerierung mit `build_runner` |
| Einstellungen | `shared_preferences` (Theme, Demo-Modus, TV-Killer-Einstellungen) |
| IR-Blaster | Eigener Kotlin-`MethodChannel` in `MainActivity.kt` → `android.hardware.ConsumerIrManager` |
| Gerätekatalog | Gebündelte SQLite-Datei `assets/catalog/flipper_irdb.db`, erzeugt aus Flipper-IRDB (CC0) per `tool/build_catalog.dart` |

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
│       ├── AndroidManifest.xml   Berechtigungen, Dateihandler (Intent-Filter)
│       ├── kotlin/de/whosaidtim/ultraremote/
│       │   ├── MainActivity.kt   FlutterActivity + Platform Channels
│       │   ├── IrBlasterChannel.kt  Kapselung von ConsumerIrManager
│       │   └── FileIntentChannel.kt Empfang eingehender .ultraremote-Dateien
│       └── res/xml/file_paths.xml  FileProvider-Pfade fürs Teilen
├── assets/
│   └── catalog/
│       ├── flipper_irdb.db       Gebündelte Gerätedatenbank (erzeugt)
│       └── LICENSE-Flipper-IRDB.txt
├── lib/
│   ├── main.dart                 Einstiegspunkt (ProviderScope, Initialisierung)
│   ├── app.dart                  UltraRemoteApp: MaterialApp.router, Theme, Locale de
│   ├── backend/                  Fachlogik – ohne Widgets
│   │   ├── models/               Datenmodelle (frei von Flutter-Abhängigkeiten)
│   │   ├── ir/                   IR-Protokolle, Encoder-Registry, Pronto, Raw, Validierung
│   │   ├── flipper/              Flipper-Zero-.ir-Parser, Konverter, Importer
│   │   ├── exchange/             .ultraremote-Codec (JSON) und Import/Export/Teilen
│   │   ├── macros/               Makro-Engine
│   │   ├── tv_killer/            TV-Killer-Daten und Ablaufsteuerung
│   │   ├── catalog/              Zugriff auf die gebündelte Gerätedatenbank
│   │   ├── database/             Drift-Datenbank (Tabellen, AppDatabase, DAOs)
│   │   ├── repositories/         Repository-Schicht über der Datenbank
│   │   ├── platform/             Platform-Channel-Clients (IR, Datei-Intent) + Demo-Transmitter
│   │   └── util/                 Kleine Hilfsfunktionen (Hex, Zeit, IDs)
│   └── frontend/                 Alles Sichtbare – nutzt nur die Backend-Schnittstellen
│       ├── theme/                Themes, Theme-Controller (Hell/Dunkel/System, Dynamic Color)
│       ├── router/               go_router-Konfiguration
│       ├── providers/            Riverpod-Provider (Brücke Backend ↔ UI)
│       ├── screens/              Bildschirme nach Bereichen (shell, home, room, remote, macros, finder, tv_killer, exchange, settings)
│       ├── widgets/              Wiederverwendbare Widgets
│       ├── dialogs/              Dialoge (Raum, Fernbedienung, Signal-Editor, Bestätigungen)
│       └── utils/                Haptik, Formatierung
├── tool/
│   ├── build_catalog.dart        Erzeugt assets/catalog/flipper_irdb.db aus einer Flipper-IRDB-Kopie
│   └── build_tvkill_data.py      Erzeugt lib/backend/tv_killer/tv_kill_data.dart aus 42sk/tvkill
└── test/                         Tests (Unit, Widget, Backend; test/helpers für Testdatenbank)
```

## 5. Architektur

### Schichten

- **`lib/backend/`** enthält die gesamte Fachlogik. Modelle und IR-Logik sind reines Dart; Datenbank-, Katalog- und Platform-Channel-Zugriffe sind dahinter gekapselt. Backend-Code importiert **keine** Widgets oder UI-Pakete.
- **`lib/frontend/`** enthält UI, Theme, Routing und Riverpod-Provider. Provider in `frontend/providers/` verbinden Repositories aus dem Backend mit den Screens.
- **Nativ (`android/`)**: `MainActivity` registriert die Platform Channels. Der IR-Kanal heißt `de.whosaidtim.ultraremote/ir` (Methoden: `hasIrEmitter`, `getCarrierFrequencies`, `transmit`), der Datei-Kanal `de.whosaidtim.ultraremote/files` (Methoden: `getPendingImport`, `shareFile`; Rückruf `onFileImport`).

### Datenfluss IR-Signal

1. Ein `IrCode` (Backend-Modell) beschreibt ein Signal: Format (`protocol`, `pronto`, `raw`), Protokoll-ID, Parameter, Frequenz und optional ein zwischengespeichertes Timing-Muster.
2. `IrEncoderRegistry.compile(code)` erzeugt ein `IrSignal` (Frequenz + Puls-/Pausenfolge in Mikrosekunden). Protokolle mit Toggle-Bit (RC5, RC6, Marantz, Thomson) verwalten ihren Toggle-Zustand im Encoder.
3. Der `IrTransmitter` sendet das Signal: auf Android über den Platform Channel an `ConsumerIrManager.transmit`, im Demo-Modus (kein IR-Blaster) wird nur simuliert und ein Ereignis protokolliert.

### Datenbank

- `AppDatabase` (Drift) speichert Räume, Fernbedienungen, Tasten, Makros, Makroschritte und Sortierungen.
- Sortierung: Pro Kategorie (Startbildschirm = `home`, jeder Raum = `room:<id>`) wird die Sortierart (`az`, `za`, `custom`) und die benutzerdefinierte Reihenfolge (Liste von Fernbedienungs-IDs) persistiert.
- Der Gerätekatalog liegt als separate, schreibgeschützte SQLite-Datei in `assets/catalog/flipper_irdb.db` (ca. 10 MB: 843 Marken, 2.043 Geräte, 37.638 Signale) und wird beim ersten Start in das App-Datenverzeichnis kopiert (`CatalogLoader`). Tabellen: `meta`, `brands`, `devices`, `signals` (Signal als `code_json` im `IrCode`-JSON-Format, `canonical` für kanonische Funktionen wie `power`, `vol_up`, `ok`). Nach einem Neuaufbau des Katalogs muss `CatalogSchema.catalogVersion` erhöht werden.
- SQLite läuft über das Paket `sqlite3` (Native Assets); in Tests werden In-Memory-Datenbanken über `test/helpers/test_database.dart` erzeugt.

### `.ultraremote`-Format

JSON mit den Feldern `format: "ultraremote"`, `version` (aktuell 1), `exportedAt`, `app` und `remotes` (Liste von Fernbedienungen inkl. Tasten und Signalen). Räume und Makros werden beim Voll-Export mitgeführt (`rooms`, `macros`). Details im Codec unter `lib/backend/exchange/`.

## 6. Konventionen

### Dart

- Einrückung 2 Leerzeichen, Zeilen max. ~80–100 Zeichen, `flutter_lints` ist aktiv.
- Material-Import immer `package:material_ui/material_ui.dart`.
- Doc-Kommentare (`///`) und Kommentare auf Deutsch, nur wo sie Mehrwert bieten.
- Öffentliche Klassen/Modelle mit `final`-Feldern, `const`-Konstruktoren wo möglich, `copyWith`, `toJson`/`fromJson`.
- Riverpod: `Notifier`/`AsyncNotifier` mit `NotifierProvider`/`AsyncNotifierProvider`; keine Code-Generierung.
- Fehlermeldungen für Nutzer auf Deutsch und konkret (was ist falsch, wie korrigieren).
- Haptik (`HapticFeedback.selectionClick()` / `lightImpact()`) bei jedem Tastendruck auf IR-Tasten, FABs und wichtigen Aktionen.

### Benennung

- Dateien: `snake_case.dart`; Klassen: `UpperCamelCase`; IDs/Protokolle: `lower_snake` bzw. etablierte Namen (`nec`, `necext`, `samsung32`, `rc5`, `rc6`, `sirc12`/`sirc15`/`sirc20`, `kaseikyo`, …).
- UI-Texte direkt auf Deutsch im Code (kein `l10n`-Framework nötig, da nur Deutsch).

### Git

- Branch `main`, Remote `origin`.
- Commit-Messages: Imperativ, Deutsch, mit Umlauten, z. B. `Füge NEC-Encoder mit Tests hinzu`.
- Jeder Arbeitsschritt = ein Commit, danach `git push`.
- Umlaute in Commit-Messages sicher über eine UTF-8-Datei und `git commit -F <datei>` übergeben (Windows-PowerShell-Kodierung).

## 7. Build-, Analyse- und Testbefehle

Auf diesem Rechner liegt Flutter nicht im PATH; die absoluten Pfade verwenden:

```powershell
$flutter = "C:\Users\whosaidtim\flutter\bin\flutter.bat"
$env:JAVA_HOME = "C:\Users\whosaidtim\jdk21"

& $flutter pub get
& $flutter analyze
& $flutter test
& $flutter build apk --debug
```

- Android SDK: `C:\Users\whosaidtim\Android\Sdk` (Platform 36, Build-Tools 36.0.0, Platform-Tools); JDK 21: `C:\Users\whosaidtim\jdk21` (bereits per `flutter config` hinterlegt).
- Drift-Code generieren: `& $flutter pub run build_runner build --delete-conflicting-outputs`.
- Katalogdatenbank neu erzeugen: `dart run tool/build_catalog.dart <pfad-zur-Flipper-IRDB>` (überschreibt `assets/catalog/flipper_irdb.db`; danach `catalogVersion` in `lib/backend/catalog/catalog_schema.dart` erhöhen).
- TV-Killer-Daten neu erzeugen: `python tool/build_tvkill_data.py <pfad-zu-tvkill>`.

## 8. Referenzen (lokale Arbeitskopien nicht im Repo)

- `iodn/android-ir-blaster` (GPL-3.0): `lib/ir/protocols/*.dart`, `lib/ir/pronto_hex.dart` – Protokoll-Zeitdiagramme und Felddefinitionen.
- `42sk/tvkill` (GPL-3.0): `BrandContainer.kt`, `Pattern.java` – Marken, Power-/Mute-Muster und Umrechnung (`Wert * (1000000 / Frequenz)` µs).
- `flipperdevices/flipperzero-firmware`: `lib/infrared/encoder_decoder/*` – Referenz für das Flipper-Format (NEC, NECext, NEC42, Samsung32, RC5/RC5X, RC6, SIRC, Kaseikyo, RCA, Pioneer).
- `Lucaslhm/Flipper-IRDB` (CC0-1.0): 2.057 `.ir`-Dateien, ca. 37.850 Signale (29.484 geparst, 8.353 raw) – Quelle des Katalogs.

## 9. Aktueller Stand

- [x] Projektgrundgerüst, Abhängigkeiten, Android-Konfiguration (App-ID, Label, TRANSMIT_IR), Lizenz, Dokumentation
- [x] IR-Encoder (22 Protokolle), Pronto-Hex, Raw-Timings, Encoder-Registry
- [x] Datenbank & Repositories (Räume, Fernbedienungen, Tasten, Makros, Sortierung)
- [x] Flipper-`.ir`-Parser, Konverter und Importer
- [x] `.ultraremote`-Codec und Import-/Export-Service
- [x] Gerätekatalog aus Flipper-IRDB (`tool/build_catalog.dart`, `assets/catalog/flipper_irdb.db`, `CatalogRepository`, `CatalogLoader`)
- [ ] Makro-Engine und TV-Killer-Daten/-Steuerung (Backend)
- [ ] Natives Android: IR-Blaster-Kanal, Datei-Intent-Kanal, Manifest-Filter
- [ ] Theme, Dynamic Color, Router, App-Shell
- [ ] Startbildschirm, Räume, Favoriten, Sortierung
- [ ] Fernbedienungs-Ansicht & manueller Editor mit „Signal testen“
- [ ] Makros & Makro-Editor (UI)
- [ ] Signal-Finder (UI)
- [ ] Flipper-`.ir`-Import (UI)
- [ ] `.ultraremote` Import/Export/Teilen (UI) + Dateihandler
- [ ] TV-Killer-Modus (UI)
- [ ] Tests & finaler Debug-APK-Build
