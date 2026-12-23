import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_icons/simple_icons.dart';

/// Markenzeichen in der 36-dp-Box: echtes Logo, wenn ein
/// offline nutzbares SimpleIcons-Zeichen oder ein gebündeltes
/// SVG vorhanden ist, sonst die ersten zwei Buchstaben der
/// Marke auf einer ruhigen, aus dem Namen abgeleiteten
/// Hintergrundfarbe.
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
    '3m': SimpleIcons.n3m,
    'acer': SimpleIcons.acer,
    'android': SimpleIcons.android,
    'apple': SimpleIcons.apple,
    'asus': SimpleIcons.asus,
    'audiotechnica': SimpleIcons.audiotechnica,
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
    'maytag': SimpleIcons.maytag,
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
    'seagate': SimpleIcons.seagate,
    'sennheiser': SimpleIcons.sennheiser,
    'sharp': SimpleIcons.sharp,
    'siemens': SimpleIcons.siemens,
    'sonos': SimpleIcons.sonos,
    'sony': SimpleIcons.sony,
    'tesla': SimpleIcons.tesla,
    'toshiba': SimpleIcons.toshiba,
    'vestel': SimpleIcons.vestel,
    'xiaomi': SimpleIcons.xiaomi,
    'yamaha': SimpleIcons.yamahacorporation,
  };

  /// Gebündelte SVG-Logos für Marken ohne SimpleIcons-Zeichen
  /// (aus theSVG und Wikimedia Commons, offline in der App).
  static const Map<String, String> _assetByBrandKey = <String, String>{
    'aeg': 'assets/brand_logos/aeg.svg',
    'akg': 'assets/brand_logos/akg.svg',
    'amana': 'assets/brand_logos/amana.svg',
    'amazon': 'assets/brand_logos/amazon.svg',
    'anker': 'assets/brand_logos/anker.svg',
    'ariston': 'assets/brand_logos/ariston.svg',
    'bangandolufsen': 'assets/brand_logos/bangolufsen.png',
    'bbk': 'assets/brand_logos/bbk.svg',
    'beko': 'assets/brand_logos/beko.svg',
    'blackanddecker': 'assets/brand_logos/blackdecker.png',
    'bowersandwilkins': 'assets/brand_logos/bowerswilkins.png',
    'breville': 'assets/brand_logos/breville.png',
    'cambridgeaudio': 'assets/brand_logos/cambridgeaudio.png',
    'candy': 'assets/brand_logos/candy.svg',
    'canon': 'assets/brand_logos/canon.svg',
    'casio': 'assets/brand_logos/casio.svg',
    'changhong': 'assets/brand_logos/changhong.svg',
    'costco': 'assets/brand_logos/costco.svg',
    'daewoo': 'assets/brand_logos/daewoo.svg',
    'disney': 'assets/brand_logos/disney.svg',
    'domo': 'assets/brand_logos/domo.svg',
    'electrolux': 'assets/brand_logos/electrolux.svg',
    'frigidaire': 'assets/brand_logos/frigidaire.png',
    'gibson': 'assets/brand_logos/gibson.png',
    'gorenje': 'assets/brand_logos/gorenje.svg',
    'gree': 'assets/brand_logos/gree.svg',
    'grundig': 'assets/brand_logos/grundig.svg',
    'haier': 'assets/brand_logos/haier.svg',
    'harmankardon': 'assets/brand_logos/harmankardon.png',
    'hasbro': 'assets/brand_logos/hasbro.svg',
    'hisense': 'assets/brand_logos/hisense.svg',
    'honeywell': 'assets/brand_logos/honeywell.svg',
    'hoover': 'assets/brand_logos/hoover.png',
    'indesit': 'assets/brand_logos/indesit.svg',
    'jvc': 'assets/brand_logos/jvc.svg',
    'kenmore': 'assets/brand_logos/kenmore.png',
    'kenwood': 'assets/brand_logos/kenwood.svg',
    'kitchenaid': 'assets/brand_logos/kitchenaid.png',
    'koss': 'assets/brand_logos/koss.png',
    'lego': 'assets/brand_logos/lego.svg',
    'loewe': 'assets/brand_logos/loewe.svg',
    'marantz': 'assets/brand_logos/marantz.svg',
    'marshall': 'assets/brand_logos/marshall.svg',
    'medion': 'assets/brand_logos/medion.png',
    'metz': 'assets/brand_logos/metz.svg',
    'microsoft': 'assets/brand_logos/microsoft.svg',
    'midea': 'assets/brand_logos/midea.svg',
    'miele': 'assets/brand_logos/miele.svg',
    'nakamichi': 'assets/brand_logos/nakamichi.svg',
    'nintendo': 'assets/brand_logos/nintendo.svg',
    'nordmende': 'assets/brand_logos/nordmende.svg',
    'onkyo': 'assets/brand_logos/onkyo.svg',
    'philips': 'assets/brand_logos/philips.svg',
    'pioneer': 'assets/brand_logos/pioneer.svg',
    'rca': 'assets/brand_logos/rca.svg',
    'regal': 'assets/brand_logos/regal.svg',
    'roland': 'assets/brand_logos/roland.svg',
    'rowenta': 'assets/brand_logos/rowenta.png',
    'russellhobbs': 'assets/brand_logos/russellhobbs.png',
    'saba': 'assets/brand_logos/saba.png',
    'sanyo': 'assets/brand_logos/sanyo.png',
    'shure': 'assets/brand_logos/shure.png',
    'skyworth': 'assets/brand_logos/skyworth.png',
    'smeg': 'assets/brand_logos/smeg.png',
    'tannoy': 'assets/brand_logos/tannoy.png',
    'tcl': 'assets/brand_logos/tcl.svg',
    'teac': 'assets/brand_logos/teac.svg',
    'tefal': 'assets/brand_logos/tefal.svg',
    'telefunken': 'assets/brand_logos/telefunken.svg',
    'thomson': 'assets/brand_logos/thomson.svg',
    'viewsonic': 'assets/brand_logos/viewsonic.svg',
    'westinghouse': 'assets/brand_logos/westinghouse.png',
    'whirlpool': 'assets/brand_logos/whirlpool.svg',
    'zanussi': 'assets/brand_logos/zanussi.svg',
  };

  /// Badges und Schilde mit Negativschrift (Schild, Badge)
  /// liegen bereits als Graustufen-Datei vor und werden
  /// ungetönt gezeigt; alle anderen Logos werden einfarbig
  /// getönt (schwarz/weiß, keine Farbe).
  static const Set<String> _grayscaleBrandKeys = <String>{
    'hoover',
    'metz',
    'miele',
    'philips',
    'tcl',
    'zanussi',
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

  Text _initialsText(String key, Color color) {
    return Text(
      _initials(key, brandName),
      maxLines: 1,
      style: TextStyle(
        color: color,
        fontSize: size * 0.36,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.4,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final key = _brandKey(brandName);
    final glyph = _logoByBrandKey[key];
    final asset = _assetByBrandKey[key];
    final hasLogo = glyph != null || asset != null;
    final fallbackBackground = hasLogo ? null : _initialBackground(scheme, key);
    final background = fallbackBackground ?? scheme.secondaryContainer;
    final foreground = !hasLogo
        ? (background.computeLuminance() > 0.45
              ? scheme.onSurface
              : const Color(0xffffffff))
        : scheme.onSecondaryContainer;

    // Alle Logos nutzen dieselbe Außenbox (72 % der Box):
    // Der Abstand zum Rand ist dadurch an jeder Seite
    // mindestens gleich; breite oder hohe Logos werden
    // proportional eingepasst statt am Rand anzustoßen.
    final logoExtent = size * 0.72;
    final Widget child;
    if (glyph != null) {
      child = Icon(glyph, size: logoExtent, color: foreground);
    } else if (asset != null) {
      final grayscale = _grayscaleBrandKeys.contains(key);
      // Feste quadratische Außenbox: Nur über straffe
      // Vorgaben bleibt die Logo-Breite wirklich begrenzt
      // (flutter_svg zieht sonst auf die volle Breite auf).
      child = SizedBox.square(
        dimension: logoExtent,
        child: asset.endsWith('.png')
            ? Image.asset(
                asset,
                fit: BoxFit.contain,
                color: grayscale ? null : foreground,
                frameBuilder: (context, child, frame, synchronousCall) =>
                    (synchronousCall || frame != null)
                    ? child
                    : _initialsText(key, foreground),
              )
            : SvgPicture.asset(
                asset,
                fit: BoxFit.contain,
                colorFilter: grayscale
                    ? null
                    : ColorFilter.mode(foreground, BlendMode.srcIn),
                placeholderBuilder: (_) => _initialsText(key, foreground),
              ),
      );
    } else {
      child = _initialsText(key, foreground);
    }

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: child,
      ),
    );
  }
}
