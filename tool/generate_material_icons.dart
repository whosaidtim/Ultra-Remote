// Erzeugt `lib/frontend/utils/all_material_icons.dart` aus der Icons-Klasse
// der verwendeten material_ui-Version (Pub-Cache).
//
// Aufruf (aus dem Repository-Root):
//   dart run tool/generate_material_icons.dart [pfad-zur-icons.dart] [ausgabepfad]
//
// Ohne Argumente wird die icons.dart der bevorzugten material_ui-Version
// (siehe [_preferredVersion]) im Pub-Cache gesucht (PUB_CACHE,
// %LOCALAPPDATA%\Pub\Cache unter Windows bzw. ~/.pub-cache); liegt diese
// Version nicht vor, wird die höchste gefundene material_ui-Version
// verwendet. Die erzeugte Datei liegt danach direkt im Repository vor und
// muss nicht bei jedem Build neu erzeugt werden.
//
// Regeln für die erzeugten Einträge:
// - Schlüssel = Member-Name aus der Icons-Klasse (ist in material_ui
//   bereits snake_case, z. B. `power_settings_new` -> 'power_settings_new').
// - Bezeichnung = Schlüssel an '_' zerlegt, jedes Wort großgeschrieben
//   (z. B. 'Power Settings New').
// - Reihenfolge: alphabetisch nach Schlüssel.

import 'dart:io';

/// Bevorzugte material_ui-Version; beim material_ui-Update mit erhöhen
/// (muss zur Version in pubspec.yaml / pubspec.lock passen).
const String _preferredVersion = '1.14.0';

void main(List<String> arguments) {
  final source = _findIconsSource(arguments);
  if (source == null) {
    stderr.writeln(
      'icons.dart von material_ui nicht gefunden. Bitte Pfad zur '
      'icons.dart als erstes Argument übergeben oder material_ui per '
      '"flutter pub get" in den Pub-Cache laden.',
    );
    exit(66);
  }

  final section = _iconsClassSection(source.readAsStringSync());
  final names = _memberNames(section);
  if (names.isEmpty) {
    stderr.writeln(
      'Keine "static const IconData"-Member in ${source.path} gefunden.',
    );
    exit(65);
  }

  final output = _outputFile(arguments);
  final version = _versionFromPath(source.path);
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(_render(names, version));
  stdout.writeln(
    '${names.length} Material-Symbole geschrieben nach ${output.path}',
  );
}

/// Liefert die Quelldatei: explizites Argument oder Suche im Pub-Cache.
File? _findIconsSource(List<String> arguments) {
  if (arguments.isNotEmpty) {
    final file = File(arguments[0]);
    return file.existsSync() ? file : null;
  }
  final hostedDirs = _pubCacheHostedDirs();
  // Zuerst die bevorzugte Version, dann die höchste gefundene Version.
  for (final hostedDir in hostedDirs) {
    final preferred = File(
      '$hostedDir/material_ui-$_preferredVersion/lib/src/icons.dart',
    );
    if (preferred.existsSync()) return preferred;
  }
  File? best;
  List<int> bestVersion = <int>[-1, -1, -1];
  final versionPattern = RegExp(r'material_ui-(\d+)\.(\d+)\.(\d+)$');
  for (final hostedDir in hostedDirs) {
    final dir = Directory(hostedDir);
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(followLinks: false)) {
      final match = versionPattern.firstMatch(entity.path);
      if (match == null) continue;
      final candidate = File('${entity.path}/lib/src/icons.dart');
      if (!candidate.existsSync()) continue;
      final version = <int>[
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      ];
      if (_compareVersions(version, bestVersion) > 0) {
        bestVersion = version;
        best = candidate;
      }
    }
  }
  return best;
}

/// Die üblichen Pub-Cache-Verzeichnisse (hosted/pub.dev) je nach Umgebung.
List<String> _pubCacheHostedDirs() {
  final environment = Platform.environment;
  final dirs = <String>[];
  void add(String? cacheRoot) {
    if (cacheRoot == null || cacheRoot.isEmpty) return;
    dirs.add('$cacheRoot/hosted/pub.dev');
  }

  add(environment['PUB_CACHE']);
  final localAppData = environment['LOCALAPPDATA'];
  if (localAppData != null && localAppData.isNotEmpty) {
    add('$localAppData/Pub/Cache');
  }
  add(environment['HOME'] == null ? null : '${environment['HOME']}/.pub-cache');
  final userProfile = environment['USERPROFILE'];
  if (userProfile != null && userProfile.isNotEmpty) {
    add('$userProfile/.pub-cache');
  }
  return dirs;
}

int _compareVersions(List<int> a, List<int> b) {
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i].compareTo(b[i]);
  }
  return 0;
}

/// Sucht die material_ui-Version in einem Pfad (z. B. `material_ui-1.14.0`).
String? _versionFromPath(String path) {
  final match = RegExp(r'material_ui-(\d+\.\d+\.\d+)').firstMatch(path);
  return match?.group(1);
}

/// Ausgabedatei: zweites Argument oder Standard im Repository
/// (Verzeichnis des Skripts ist `tool/`, das Repository liegt darüber).
File _outputFile(List<String> arguments) {
  if (arguments.length > 1) return File(arguments[1]);
  final scriptDir = File(Platform.script.toFilePath()).parent;
  final repoRoot = scriptDir.parent;
  return File(
    '${repoRoot.path}/lib/frontend/utils/all_material_icons.dart',
  );
}

/// Schneidet alles vor der Icons-Klasse ab, damit nur deren Member zählen
/// (davor steht z. B. PlatformAdaptiveIcons mit gewöhnlichen Gettern).
String _iconsClassSection(String content) {
  final marker = 'abstract final class Icons';
  final index = content.indexOf(marker);
  if (index < 0) {
    stderr.writeln('Klassenabschnitt "$marker" nicht gefunden.');
    exit(65);
  }
  return content.substring(index);
}

/// Alle `static const IconData`-Membernamen, alphabetisch sortiert.
List<String> _memberNames(String section) {
  final pattern = RegExp(r'static\s+const\s+IconData\s+([A-Za-z0-9_]+)\s*=');
  final names = <String>{
    for (final match in pattern.allMatches(section)) match.group(1)!,
  }.toList()
    ..sort();
  return names;
}

/// Lesbare Bezeichnung: Schlüssel an '_' zerlegt, Wörter großgeschrieben.
String _labelFor(String key) {
  final words = key
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
  return words.join(' ');
}

/// Text in ein einfaches Dart-Stringliteral (mit Hochkommas) einbetten.
String _dartString(String value) {
  final escaped = value
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll(r'$', r'\$');
  return "'$escaped'";
}

String _render(List<String> names, String? version) {
  final buffer = StringBuffer()
    ..writeln('// Generiert von tool/generate_material_icons.dart – '
        'nicht von Hand bearbeiten.')
    ..writeln('//')
    ..writeln('// Vollständige Liste aller `static const IconData`-Member der '
        'Icons-Klasse')
    ..writeln(
      '// aus material_ui ${version ?? '(unbekannte Version)'} '
      '(icons.dart im Pub-Cache): ${names.length} Einträge,',
    )
    ..writeln('// alphabetisch nach Schlüssel sortiert.')
    ..writeln('// Schlüssel = Member-Name (bereits snake_case, z. B. '
        "'power_settings_new').")
    ..writeln('// Bezeichnung = Schlüssel an \'_\' zerlegt und jedes Wort '
        'großgeschrieben')
    ..writeln('// (z. B. \'Power Settings New\').')
    ..writeln('// Neu erzeugen: dart run tool/generate_material_icons.dart')
    ..writeln()
    ..writeln("import 'package:material_ui/material_ui.dart';")
    ..writeln()
    ..writeln("import 'icon_catalog.dart';")
    ..writeln()
    ..writeln('/// Alle Material-Symbole der verwendeten material_ui-Version.')
    ..writeln('const List<IconOption> kAllMaterialIcons = <IconOption>[');
  for (final name in names) {
    buffer.writeln(
      '  IconOption(${_dartString(name)}, Icons.$name, '
      '${_dartString(_labelFor(name))}),',
    );
  }
  buffer.writeln('];');
  return buffer.toString();
}
