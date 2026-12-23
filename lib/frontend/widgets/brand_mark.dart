import 'package:material_ui/material_ui.dart';
import 'package:simple_icons/simple_icons.dart';

/// Markenzeichen in der 36-dp-Box: echtes Logo, wenn ein
/// offline nutzbares SimpleIcons-Zeichen vorhanden ist,
/// sonst die ersten zwei Buchstaben der Marke auf einer
/// ruhigen, aus dem Namen abgeleiteten Hintergrundfarbe.
class BrandMark extends StatelessWidget {
  final String brandName;
  final double size;

  const BrandMark({super.key, required this.brandName, this.size = 36});

  static String _brandKey(String name) {
    var value = name.trim().toLowerCase();
    value = value
        .replaceAll('&', 'and')
        .replaceAll('ä', 'a')
        .replaceAll('ö', 'o')
        .replaceAll('ü', 'u')
        .replaceAll('ß', 'ss')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e');
    return value.replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  static const Map<String, IconData> _logoByBrandKey = <String, IconData>{
    'acer': SimpleIcons.acer,
    'android': SimpleIcons.android,
    'apple': SimpleIcons.apple,
    'asus': SimpleIcons.asus,
    'beats': SimpleIcons.beats,
    'bosch': SimpleIcons.bosch,
    'bose': SimpleIcons.bose,
    'corsair': SimpleIcons.corsair,
    'delonghi': SimpleIcons.delonghi,
    'dell': SimpleIcons.dell,
    'denon': SimpleIcons.denon,
    'ecovacs': SimpleIcons.ecovacs,
    'epson': SimpleIcons.epson,
    'fujifilm': SimpleIcons.fujifilm,
    'fujitsu': SimpleIcons.fujitsu,
    'generalelectric': SimpleIcons.generalelectric,
    'hewlettpackard': SimpleIcons.hp,
    'hitachi': SimpleIcons.hitachi,
    'hp': SimpleIcons.hp,
    'huawei': SimpleIcons.huawei,
    'irobot': SimpleIcons.irobot,
    'jbl': SimpleIcons.jbl,
    'kodak': SimpleIcons.kodak,
    'lenovo': SimpleIcons.lenovo,
    'lg': SimpleIcons.lg,
    'mi': SimpleIcons.xiaomi,
    'mitsubishi': SimpleIcons.mitsubishi,
    'msi': SimpleIcons.msi,
    'nec': SimpleIcons.nec,
    'nikon': SimpleIcons.nikon,
    'nokia': SimpleIcons.nokia,
    'nvidia': SimpleIcons.nvidia,
    'oneplus': SimpleIcons.oneplus,
    'oppo': SimpleIcons.oppo,
    'panasonic': SimpleIcons.panasonic,
    'playstation': SimpleIcons.playstation,
    'qnap': SimpleIcons.qnap,
    'razer': SimpleIcons.razer,
    'roku': SimpleIcons.roku,
    'samsung': SimpleIcons.samsung,
    'sennheiser': SimpleIcons.sennheiser,
    'sharp': SimpleIcons.sharp,
    'siemens': SimpleIcons.siemens,
    'sonos': SimpleIcons.sonos,
    'sony': SimpleIcons.sony,
    'toshiba': SimpleIcons.toshiba,
    'vestel': SimpleIcons.vestel,
    'xiaomi': SimpleIcons.xiaomi,
    'yamaha': SimpleIcons.yamahacorporation,
  };

  Color _initialBackground(ColorScheme scheme, String key) {
    var hash = 0;
    for (final rune in key.runes) {
      hash = (hash * 31 + rune) & 0x7fffffff;
    }
    final hue = (hash % 360).toDouble();
    final isDark = scheme.brightness == Brightness.dark;
    return _colorFromHsl(hue, 0.32, isDark ? 0.3 : 0.82);
  }

  static Color _colorFromHsl(double hue, double saturation, double lightness) {
    final chroma = (1 - (2 * lightness - 1).abs()) * saturation;
    final x = chroma * (1 - (((hue / 60) % 2) - 1).abs());
    final m = lightness - chroma / 2;
    final double r;
    final double g;
    final double b;
    if (hue < 60) {
      r = chroma;
      g = x;
      b = 0;
    } else if (hue < 120) {
      r = x;
      g = chroma;
      b = 0;
    } else if (hue < 180) {
      r = 0;
      g = chroma;
      b = x;
    } else if (hue < 240) {
      r = 0;
      g = x;
      b = chroma;
    } else if (hue < 300) {
      r = x;
      g = 0;
      b = chroma;
    } else {
      r = chroma;
      g = 0;
      b = x;
    }
    return Color.fromARGB(
      255,
      ((r + m) * 255).round(),
      ((g + m) * 255).round(),
      ((b + m) * 255).round(),
    );
  }

  String _initials(String key, String name) {
    if (key.length >= 2) return key.substring(0, 2).toUpperCase();
    if (key.isNotEmpty) return key.toUpperCase();
    final trimmed = name.trim();
    return trimmed.isEmpty ? '?' : trimmed.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final key = _brandKey(brandName);
    final logo = _logoByBrandKey[key];
    final fallbackBackground = logo == null
        ? _initialBackground(scheme, key)
        : null;
    final background = fallbackBackground ?? scheme.secondaryContainer;
    final foreground = logo == null
        ? (background.computeLuminance() > 0.45
              ? scheme.onSurface
              : const Color(0xffffffff))
        : scheme.onSecondaryContainer;

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: logo == null
            ? Text(
                _initials(key, brandName),
                maxLines: 1,
                style: TextStyle(
                  color: foreground,
                  fontSize: size * 0.36,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              )
            : Icon(logo, size: size * 0.58, color: foreground),
      ),
    );
  }
}
