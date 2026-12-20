# Ultra Remote

**Ultra Remote** ist eine universelle, moderne IR-Blaster-Fernbedienungs-App für Android – gebaut mit Flutter, Material 3 (Material You) und einem eigenen nativen Kotlin-Platform-Channel für den `ConsumerIrManager`.

Primär entwickelt für ein Xiaomi 17 Ultra, aber kompatibel mit jedem Android-Gerät mit IR-Blaster (Android 7.0+ / API 24+). Auf Geräten ohne IR-Blaster erscheint ein deutlicher Hinweis; Sendeversuche unterbleiben dann mit klarer Fehlermeldung.

## Funktionen

- [x] **Design & UX:** Material 3 / Material You mit Dynamic Colors (Android 12+), schickem Fallback-Theme mit zehn Akzentfarben, hellem und dunklem AMOLED-Theme, flüssigen Animationen und haptischem Feedback bei jedem Tastendruck. Vollständig deutsch.
- [x] **Startbildschirm, Räume & Favoriten:** Räume (z. B. Wohnzimmer, Schlafzimmer, Küche) anlegen, bearbeiten und löschen; Fernbedienungen direkt auf dem Startbildschirm anlegen; angeheftete Favoriten erscheinen ganz oben.
- [x] **Persistente Sortierung:** In jeder Kategorie (Startbildschirm und jeder Raum) gibt es A–Z, Z–A und benutzerdefinierte Reihenfolge per Drag & Drop. Sortierart und Reihenfolge werden pro Kategorie lokal gespeichert.
- [x] **Manuelle Fernbedienungen & Tasten:** Protokollbasiert (22 Protokolle: NEC, NEC2, NECext, NEC42, NECx1, NECx2, Samsung32, Samsung36, RC5, RC5X, RC6, Sony SIRC-12/15/20, Kaseikyo, JVC, Sharp, Denon, Marantz, Pioneer, RCA, Thomson7), Pronto-HEX (Raw 0000 und gelernt 0100) oder Raw-Timings (Frequenz + Pulsfolge). Mit Validierung, klaren deutschen Fehlermeldungen und „Signal testen“ direkt im Editor.
- [x] **Makros:** Mehrere IR-Befehle nacheinander ausführen (z. B. „Filmabend“), mit einstellbarer Pause nach jedem Befehl, Umsortieren, Bearbeiten und einem Ausführungsbildschirm mit Fortschritt und Stopp. Erreichbar über den Button oben rechts auf dem Startbildschirm (nicht mehr als eigener Tab).
- [x] **Signal-Tester / Signal-Finder:** Marke und optional Modell wählen, alle passenden Fernbedienungen der Datenbank durchklicken und mit den Pflicht-Tasten testen: Ein/Aus, Lauter/Leiser, Sender +/−, Fadenkreuz (Hoch/Runter/Links/Rechts/OK) und Stumm. Passende Fernbedienungen lassen sich mit einem Tipp als eigene Fernbedienung speichern.
- [x] **Import, Export, Teilen:** Erreichbar über Einstellungen → Daten & Backup → „Import, Export & Teilen“. Nur **ein** Export-Button: Nach der Art-Auswahl (Bottom-Sheet) geschieht alles Weitere in einem Popup – vollständiges Backup bestätigen oder einzelne Geräte per Checkboxliste auswählen, dann direkt im Popup Teilen/Speichern. Und nur **ein** Import-Button, der das Format automatisch erkennt (`.ultraremote`, IR-Blaster-Backup, Flipper-`.ir`) und den passenden Import-Handler startet. Vor jedem Geräte-Import wählst du einzeln aus, welche Geräte importiert werden („Alle auswählen/abwählen“), danach Importvorschau mit „Als Kopie importieren“; beim Flipper-Import zusätzlich Kategorie-/Ort-Auswahl und Liste übersprungener Signale. Android schlägt Ultra Remote beim Antippen einer `.ultraremote`-Datei direkt zum Öffnen vor (Intent-Filter + FileProvider).
- [x] **TV-Killer-Modus:** Universal-Modus (alle bekannten TV-Marken) und Marken-Modus mit Suche, konfigurierbarem Intervall, Wiederholungsmodus, Fortschrittsanzeige (Marke, Code, Runde) und Stopp.
- [x] **Einstellungen & Über:** Design (System/Hell/Dunkel, Dynamic Colors, Akzentfarben, Haptik), Daten & Backup sowie „Über“ mit Version, Datenquellen (Flipper-IRDB, android-ir-blaster, tvkill – je eine Zeile mit Anzahl) und IR-Hardware-Status: IR-Blaster und IR-Empfänger vorhanden/nicht vorhanden, Sendefrequenzen als übersichtliche Chips und „Hardware erneut prüfen“.
- [x] **Gerätedatenbank:** Flipper-IRDB vollständig gebündelt: 843 Marken, 2.043 Geräte, 37.638 Signale – offline verfügbar.

## Screenshots

Screenshots folgen, sobald die App auf einem Gerät läuft.

## Projektstruktur

Das Flutter-Projekt liegt im Repository-Root; die fachliche Trennung erfolgt über `lib/frontend/` und `lib/backend/`.

```
lib/
  main.dart          Einstiegspunkt (Datenbank, Einstellungen, Katalog, ProviderScope)
  app.dart           MaterialApp.router mit Themes, Dynamic Colors und deutscher Lokalisierung
  frontend/          UI: Theme, Router, Provider, Screens, Widgets, Dialoge, Helfer
  backend/           Fachlogik: Modelle, IR-Encoder, Flipper-Import, .ultraremote-Austausch,
                     Makro-Engine, TV-Killer, Katalog, Drift-Datenbank, Repositories,
                     Platform-Channel-Clients
android/             Natives Android-Projekt (Kotlin: ConsumerIrManager, Datei-Intents, Manifest-Filter)
assets/catalog/      Gebündelte Gerätedatenbank (flipper_irdb.db) + CC0-Hinweis
tool/                Werkzeuge zum Erzeugen der Datenbank und der TV-Killer-Daten
test/                Backend-, Plattform- und Widget-Tests
```

Details für Mitwirkende und KI-Agenten stehen in [`agents.md`](agents.md).

## Entwicklung

Voraussetzungen: Flutter 3.50+, Android SDK (Platform 36, Build-Tools 36.0.0, NDK 28.2.13676358), JDK 21.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

Die Debug-APK liegt anschließend unter `build/app/outputs/flutter-apk/app-debug.apk`.

Datenbank neu erzeugen (optional):

```powershell
dart run tool/build_catalog.dart <pfad-zur-Flipper-IRDB>
python tool/build_tvkill_data.py <pfad-zu-tvkill>
```

## Berechtigungen & Dateihandler

- `android.permission.TRANSMIT_IR` – IR-Signale über den `ConsumerIrManager` senden.
- Intent-Filter für `.ultraremote`: eigener MIME-Typ `application/x-ultraremote` (VIEW/SEND) sowie gängige Dateitypen mit der Endung `.ultraremote` im Pfad (VIEW). Eingehende Dateien werden gelesen, das Format automatisch erkannt und der passende Import-Flow gestartet (Geräteauswahl, danach Vorschau; Flipper mit eigener Vorschau).

## Referenzen

- [iodn/android-ir-blaster](https://github.com/iodn/android-ir-blaster) – Vorbild für Protokoll-Encoder, Signalformate und UI-Ideen (GPL-3.0)
- [42sk/tvkill](https://github.com/42sk/tvkill) – Vorbild und Datenquelle für den TV-Killer-Modus (GPL-3.0)
- [Lucaslhm/Flipper-IRDB](https://github.com/Lucaslhm/Flipper-IRDB) – Gerätedatenbank (CC0-1.0)
- [flipperdevices/flipperzero-firmware](https://github.com/flipperdevices/flipperzero-firmware) – Referenz für das Flipper-`.ir`-Format und die Protokoll-Zeitdiagramme

## Lizenz

Ultra Remote steht unter der **GNU General Public License v3.0** (siehe [`LICENSE`](LICENSE)). Teile der Protokoll-Implementierungen und die TV-Killer-Daten wurden aus den oben genannten GPL-3.0-Projekten übernommen bzw. portiert. Die Gerätedatenbank entstammt der Flipper-IRDB (CC0-1.0).
