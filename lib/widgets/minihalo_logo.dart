import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class MiniHaloLogo extends StatelessWidget {
  const MiniHaloLogo({
    super.key,
    this.size = 48,
    this.borderRadius,
  });

  final double size;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.circular(size * 0.28),
      child: SvgPicture.asset(
        'assets/images/minihalo_logo.svg',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}
