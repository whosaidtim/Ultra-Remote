# Ultra Remote

**Ultra Remote** ist eine universelle, moderne IR-Blaster-Fernbedienungs-App für Android – gebaut mit Flutter, Material 3 (Material You) und einem eigenen nativen Kotlin-Platform-Channel für den `ConsumerIrManager`.

Primär entwickelt für ein Xiaomi 17 Ultra, aber kompatibel mit jedem Android-Gerät mit IR-Blaster (Android 7.0+ / API 24+). Geräte ohne IR-Blaster erhalten einen Demo-Modus mit verständlicher Meldung.

## Funktionen

Der Funktionsumfang wird schrittweise umgesetzt (Stand siehe Commit-Historie):

- [ ] Material 3 / Material You mit Dynamic Colors, hellem und dunklem AMOLED-Theme, haptischem Feedback
- [ ] Startbildschirm mit Räumen, angehefteten Favoriten und direkt angelegten Fernbedienungen
- [ ] Persistente Sortierung pro Kategorie (A–Z, Z–A, benutzerdefiniert per Drag & Drop)
- [ ] Manuelle Fernbedienungen & Tasten (Protokoll, Pronto-Hex, Raw-Timings) mit Validierung und „Signal testen“
- [ ] Makros mit mehreren IR-Befehlen und konfigurierbaren Pausen
- [ ] Signal-Tester / Signal-Finder mit Marke, Modell und Pflicht-Testtasten
- [ ] Flipper-Zero-`.ir`-Import
- [ ] Import, Export und Teilen über `.ultraremote` (JSON) inkl. Android-Dateihandler
- [ ] TV-Killer-Modus (Universal- und Marken-Modus)
- [ ] Gebündelte Gerätedatenbank auf Basis der Flipper-IRDB (CC0)

## Projektstruktur

```
lib/
  main.dart          Einstiegspunkt
  app.dart           MaterialApp, Theme, Router
  frontend/          UI, Screens, Widgets, Theme, Navigation, Dialoge, State-Anbindung
  backend/           Modelle, Datenbank, IR-Encoder, Importer, Makro-Engine, Repositories, Platform Channel
android/             Natives Android-Projekt (Kotlin, ConsumerIrManager, Intent-Filter)
assets/catalog/      Gebündelte Gerätedatenbank
tool/                Werkzeuge zum Erzeugen der Datenbank und weiterer Daten
test/                Unit- und Widget-Tests
```

Details für Mitwirkende und KI-Agenten stehen in [`agents.md`](agents.md).

## Entwicklung

Voraussetzungen: Flutter 3.50+, Android SDK (Platform 36, Build-Tools 36), JDK 21.

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

## Referenzen

- [iodn/android-ir-blaster](https://github.com/iodn/android-ir-blaster) – Vorbild für Protokoll-Encoder, Signalformate und UI-Ideen
- [42sk/tvkill](https://github.com/42sk/tvkill) – Vorbild und Datenquelle für den TV-Killer-Modus
- [Lucaslhm/Flipper-IRDB](https://github.com/Lucaslhm/Flipper-IRDB) – Gerätedatenbank (CC0-1.0)

## Lizenz

Ultra Remote steht unter der **GNU General Public License v3.0** (siehe [`LICENSE`](LICENSE)). Teile der Protokoll-Implementierungen und der TV-Killer-Daten wurden aus den oben genannten GPL-3.0-Projekten übernommen bzw. portiert.
