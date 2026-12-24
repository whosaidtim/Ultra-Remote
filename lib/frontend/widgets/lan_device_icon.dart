import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:simple_icons/simple_icons.dart';

import '../../backend/lan/lan_device.dart';

/// Gerätekennzeichen der Smart-Fernbedienungen in Listen und
/// Pille: mehrfarbiges Google-G für Cast-Funde, Android-
/// Maskottchen in klassischem Android-Grün sonst.
class LanDeviceIcon extends StatelessWidget {
  final LanDevice device;
  final double size;

  const LanDeviceIcon({super.key, required this.device, this.size = 24});

  static const Color androidGreen = Color(0xFFA4C639);

  @override
  Widget build(BuildContext context) {
    if (device.viaCast || device.type == LanDeviceType.googleCast) {
      return SvgPicture.asset(
        'assets/brand_logos/google_g.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }
    return switch (device.type) {
      LanDeviceType.roku => Icon(SimpleIcons.roku, size: size),
      LanDeviceType.lgWebOs => Icon(SimpleIcons.lg, size: size),
      LanDeviceType.samsungTizen => Icon(SimpleIcons.samsung, size: size),
      LanDeviceType.sonyBravia => Icon(SimpleIcons.sony, size: size),
      LanDeviceType.philipsJointSpace => Icon(Icons.tv, size: size),
      LanDeviceType.panasonicViera => Icon(SimpleIcons.panasonic, size: size),
      LanDeviceType.kodi => Icon(SimpleIcons.kodi, size: size),
      LanDeviceType.jellyfin => Icon(SimpleIcons.jellyfin, size: size),
      LanDeviceType.plex => Icon(SimpleIcons.plex, size: size),
      LanDeviceType.vlc => Icon(Icons.play_circle_outline, size: size),
      LanDeviceType.sonos => Icon(SimpleIcons.sonos, size: size),
      LanDeviceType.denonMarantz => Icon(SimpleIcons.denon, size: size),
      LanDeviceType.yamahaYnca => Icon(
        SimpleIcons.yamahacorporation,
        size: size,
      ),
      LanDeviceType.onkyoEiscp => Icon(Icons.speaker, size: size),
      LanDeviceType.androidTv ||
      LanDeviceType.googleCast => Icon(
        SimpleIcons.android,
        size: size,
        color: androidGreen,
      ),
    };
  }
}
