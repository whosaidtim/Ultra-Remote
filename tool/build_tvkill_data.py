#!/usr/bin/env python3
# Erzeugt lib/backend/tv_killer/tv_kill_data.dart aus dem Referenzprojekt
# 42sk/tvkill (GPL-3.0, Datei BrandContainer.kt).
#
# Aufruf:
#   python tool/build_tvkill_data.py <pfad-zu-tvkill>
#
# Die Muster in tvkill sind in Einheiten von 1/Frequenz angegeben und werden
# wie in Pattern.java umgerechnet: Dauer_us = Wert * (1000000 / Frequenz).

import os
import re
import sys

DISPLAY_NAMES = {
    "sony": "Sony",
    "samsung": "Samsung",
    "lg": "LG",
    "panasonic": "Panasonic",
    "philips": "Philips",
    "nec": "NEC",
    "sharp": "Sharp",
    "jvc": "JVC",
    "toshiba": "Toshiba",
    "mitsubishi": "Mitsubishi",
    "vizio": "Vizio",
    "rca": "RCA",
    "pioneer": "Pioneer",
    "hisense": "Hisense",
    "akai": "Akai",
    "aoc": "AOC",
}


def parse_pattern(call_text):
    numbers = [int(n) for n in re.findall(r"-?\d+", call_text)]
    if not numbers:
        return None
    # Pattern(intArrayOf(freq, ...)) oder Pattern(freq, intArrayOf(...))
    if "intArrayOf" in call_text:
        idx = call_text.index("intArrayOf")
        prefix = call_text[:idx]
        prefix_nums = [int(n) for n in re.findall(r"-?\d+", prefix)]
        arr_match = re.search(r"intArrayOf\(([^)]*)\)", call_text)
        arr = [int(n) for n in re.findall(r"-?\d+", arr_match.group(1))]
        if prefix_nums:
            freq, units = prefix_nums[0], arr
        else:
            freq, units = arr[0], arr[1:]
    else:
        freq, units = numbers[0], numbers[1:]
    return freq, units


def convert(freq, units):
    # Wie Pattern.java: Dauer in Mikrosekunden, auf ganze Zahlen gerundet.
    pattern = [int(round(u * 1000000.0 / freq)) for u in units]
    if len(pattern) % 2 == 1:
        pattern.append(30000)
    return pattern


def main():
    if len(sys.argv) < 2:
        print("Aufruf: python tool/build_tvkill_data.py <pfad-zu-tvkill>")
        sys.exit(64)
    root = sys.argv[1]
    candidates = [
        os.path.join(root, "BrandContainer.kt"),
        os.path.join(root, "app", "src", "main", "java", "com", "redirectapps", "tvkill", "BrandContainer.kt"),
    ]
    source = next((c for c in candidates if os.path.exists(c)), None)
    if not source:
        print("BrandContainer.kt nicht gefunden.")
        sys.exit(66)
    text = open(source, encoding="utf-8").read()

    # Reihenfolge aus allBrands übernehmen.
    order_match = re.search(r"val allBrands\s*=\s*arrayOf\(([^)]*)\)", text)
    order = [x.strip() for x in order_match.group(1).split(",") if x.strip()] if order_match else []

    brands = {}
    for m in re.finditer(r"private val (\w+)\s*=\s*Brand\(\s*\"([^\"]+)\"", text):
        var_name, designation = m.group(1), m.group(2)
        start = m.start()
        end = text.find("private val", start + 10)
        if end < 0:
            end = len(text)
        block = text[start:end]
        patterns = [parse_pattern(pm.group(0)) for pm in re.finditer(r"Pattern\([^)]*\)", block)]
        patterns = [p for p in patterns if p]
        if not patterns:
            continue
        power_patterns = patterns[:-1] if len(patterns) > 1 else patterns
        mute_pattern = patterns[-1] if len(patterns) > 1 else None
        brands[var_name] = {
            "designation": designation,
            "power": power_patterns,
            "mute": mute_pattern,
        }

    ordered = [v for v in order if v in brands] + [v for v in brands if v not in order]
    out = []
    out.append("// GENERIERT von tool/build_tvkill_data.py – nicht von Hand bearbeiten.")
    out.append("//")
    out.append("// Quelle: 42sk/tvkill (GPL-3.0), Datei BrandContainer.kt.")
    out.append("// Die Muster wurden wie in Pattern.java umgerechnet:")
    out.append("// Dauer in Mikrosekunden = Wert * (1000000 / Frequenz).")
    out.append("")
    out.append("/// Ein Power- oder Mute-Muster aus der TV-Kill-Datenbank.")
    out.append("class TvKillPatternData {")
    out.append("  final int frequencyHz;")
    out.append("  final List<int> pattern;")
    out.append("")
    out.append("  const TvKillPatternData({")
    out.append("    required this.frequencyHz,")
    out.append("    required this.pattern,")
    out.append("  });")
    out.append("}")
    out.append("")
    out.append("/// Eine Marke aus der TV-Kill-Datenbank.")
    out.append("class TvKillBrandData {")
    out.append("  /// Kleingeschriebene Kennung (z. B. `samsung`).")
    out.append("  final String id;")
    out.append("")
    out.append("  /// Anzeigename (z. B. `Samsung`).")
    out.append("  final String name;")
    out.append("")
    out.append("  /// Power-Muster (mindestens eines).")
    out.append("  final List<TvKillPatternData> powerPatterns;")
    out.append("")
    out.append("  /// Mute-Muster (optional).")
    out.append("  final TvKillPatternData? mutePattern;")
    out.append("")
    out.append("  const TvKillBrandData({")
    out.append("    required this.id,")
    out.append("    required this.name,")
    out.append("    required this.powerPatterns,")
    out.append("    this.mutePattern,")
    out.append("  });")
    out.append("}")
    out.append("")
    out.append("/// Alle Marken aus 42sk/tvkill in der Reihenfolge der Referenz.")
    out.append("const List<TvKillBrandData> tvKillBrands = <TvKillBrandData>[")
    total_codes = 0
    for var in ordered:
        data = brands[var]
        key = data["designation"].strip().lower()
        name = DISPLAY_NAMES.get(key, data["designation"].strip().capitalize())
        out.append("  TvKillBrandData(")
        out.append(f"    id: '{key}',")
        out.append(f"    name: '{name}',")
        out.append("    powerPatterns: <TvKillPatternData>[")
        for freq, units in data["power"]:
            pattern = convert(freq, units)
            total_codes += 1
            out.append("      TvKillPatternData(")
            out.append(f"        frequencyHz: {freq},")
            out.append(f"        pattern: <int>[{', '.join(str(x) for x in pattern)}],")
            out.append("      ),")
        out.append("    ],")
        if data["mute"]:
            freq, units = data["mute"]
            pattern = convert(freq, units)
            out.append("    mutePattern: TvKillPatternData(")
            out.append(f"      frequencyHz: {freq},")
            out.append(f"      pattern: <int>[{', '.join(str(x) for x in pattern)}],")
            out.append("    ),")
        out.append("  ),")
    out.append("];")
    out.append("")

    target = os.path.join("lib", "backend", "tv_killer", "tv_kill_data.dart")
    os.makedirs(os.path.dirname(target), exist_ok=True)
    with open(target, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out))
    print(f"{len(ordered)} Marken, {total_codes} Power-Muster -> {target}")


if __name__ == "__main__":
    main()
