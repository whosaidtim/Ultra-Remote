<div align="center">
  <img src="assets/app-icons/icon.png" alt="Ultra Remote Logo" width="112" />
  <h1>Ultra Remote</h1>
  <p>Universelle IR-Blaster-Fernbedienung für Android (ab Android 7.0) – ohne Werbung, ohne Konto, ohne Schnickschnack.</p>

  <p>
    <a href="https://github.com/whosaidtim/Ultra-Remote/releases/latest">
      <img src="https://img.shields.io/github/v/release/whosaidtim/Ultra-Remote?style=flat-square&color=1F88E6&label=Release" alt="Release" />
    </a>
    <img src="https://img.shields.io/badge/Plattform-Android%207.0%2B-3DDC84?style=flat-square&logo=android&logoColor=white" alt="Android 7.0+" />
    <img src="https://img.shields.io/badge/Flutter-Dart-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter" />
    <img src="https://img.shields.io/github/license/whosaidtim/Ultra-Remote?style=flat-square&color=555555" alt="Lizenz" />
  </p>

  <p>
    <a href="#features">Features</a> ·
    <a href="#installation">Installation</a> ·
    <a href="#galerie">Galerie</a> ·
    <a href="#datenbanken--formate">Datenbanken</a>
  </p>
</div>

---

Ultra Remote nutzt den verbauten Infrarot-Blaster deines Smartphones und packt alles rein, was man für Fernseher, Receiver, Anlagen & Co. wirklich braucht – verpackt in eine schnelle Flutter-App mit echtem AMOLED-Dunkelmodus und Material You.

## Features

- **Eigene Fernbedienungen & Räume** – Geräte nach Räumen sortieren, Favoriten anlegen und Tasten frei anpassen (Form, Farbe, Symbol, Text).
- **22 IR-Protokolle & Signal-Editor** – Unterstützt Pronto-HEX, Raw-Timings und einen eigenen Editor zum Testen und Senden.
- **Signal-Finder** – Über 830 Marken und mehr als 2.000 Geräteprofile direkt durchsuchen, testen und als eigene Fernbedienung speichern.
- **Makros & TV-Killer** – Abläufe bündeln oder im TV-Killer-Modus gezielt Power-Codes nach Marke oder universell mit einstellbarem Intervall feuern.
- **Smart-Fernbedienung** – Geräte im Netzwerk finden, koppeln und mit Touchpad oder D-Pad, Tastatur- und Spracheingabe steuern. Unterstützt Android/Google TV, Roku, LG, Samsung, Sony, Philips, Panasonic, Kodi, Jellyfin, Plex, VLC, Sonos und AV-Receiver – komplett lokal, ohne Bridge. In denselben Räumen wie deine IR-Geräte.
- **Import, Export & Papierkorb** – Fernbedienungen als `.ultraremote` sichern und teilen, Flipper-`.ir`-Dateien importieren und versehentlich gelöschte Sachen aus dem Papierkorb zurückholen.
- **Material You & Dynamic Colors** – Passt sich auf Wunsch an dein Wallpaper an oder läuft mit einer von mehreren Fallback-Akzentfarben im Hell-, Dunkel- oder Systemmodus.
- **Hardware-Check** – Zeigt dir in den Einstellungen direkt an, ob IR-Blaster und Empfänger vorhanden sind und welche Sendefrequenzen (z. B. 30–60 kHz) unterstützt werden.

## Datenbanken & Formate

Die App liefert den Katalog bewusst **nicht** statisch mit, damit die APK schlank bleibt und du immer einen aktuellen Stand hast.

- **Flipper-IRDB:** Beim ersten Start lädt Ultra Remote die Datenbank auf Wunsch (kein versteckter Auto-Download) als Zip (~21 MB) herunter und baut sie in wenigen Sekunden lokal in einem Isolate auf. Spätere Updates laufen direkt über die Einstellungen.
- **Zusatzdatenbanken (`.ultradb`):** Eigene oder geteilte Gerätedatenbanken lassen sich jederzeit nachimportieren.
- **Fernbedienungen:** Export und Import als `.ultraremote` sowie Unterstützung für Flipper-`.ir`-Dateien.

## Installation

1. Die aktuelle `app-release.apk` aus den [Releases](https://github.com/whosaidtim/Ultra-Remote/releases/latest) herunterladen.
2. Auf dem Android-Gerät (ab Android 7.0 mit IR-Blaster) installieren – ggf. Installation aus unbekannten Quellen erlauben.
3. App starten und bei Bedarf die Flipper-IRDB im Einrichtungsscreen per Fingertipp laden.

## Galerie

| Start & Räume | Signal-Finder (Marken) | Signal-Finder (Test) |
| :---: | :---: | :---: |
| <img src="assets/screenshots/start.png" alt="Startbildschirm" width="240" /> | <img src="assets/screenshots/finder-marken.png" alt="Signal-Finder Marken" width="240" /> | <img src="assets/screenshots/finder-test.png" alt="Test-Fernbedienung" width="240" /> |

| TV-Killer | Einstellungen (Design & DB) | Über & Hardware |
| :---: | :---: | :---: |
| <img src="assets/screenshots/tv-killer.png" alt="TV-Killer" width="240" /> | <img src="assets/screenshots/einstellungen-design.png" alt="Einstellungen Design" width="240" /> | <img src="assets/screenshots/einstellungen-hardware.png" alt="Über & Hardware" width="240" /> |

## Selbst bauen

```bash
git clone https://github.com/whosaidtim/Ultra-Remote.git
cd Ultra-Remote
flutter pub get
flutter build apk --release
```

Für einen offiziellen Release-Build wird eine eigene Signierung (`android/key.properties`) erwartet; ohne sie baut der Release-Build mit dem Debug-Schlüssel und ist nicht auslieferbar.

## Lizenz

Ultra Remote steht unter der [GPL-3.0](LICENSE). Die Gerätedatenbank (Flipper-IRDB) ist CC0-1.0.
