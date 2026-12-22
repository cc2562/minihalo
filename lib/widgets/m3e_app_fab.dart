import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

/// Shared M3E extended FAB used by every tab with a primary create/upload
/// action. Uses the small (56dp) size and high-contrast filled primary color
/// (primary / onPrimary) so core actions stand out on every surface.
class M3EAppFab extends StatelessWidget {
  const M3EAppFab({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return M3EExtendedFab(
      label: label,
      icon: Icon(icon),
      onPressed: onPressed,
      size: M3EExtendedFabSize.small,
      color: M3EFabColor.primaryFilled,
    );
  }
}
