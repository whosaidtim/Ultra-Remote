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
    if (device.viaCast) {
      return SvgPicture.asset(
        'assets/brand_logos/google_g.svg',
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    }
    return Icon(SimpleIcons.android, size: size, color: androidGreen);
  }
}
