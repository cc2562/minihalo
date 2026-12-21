import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

class M3EFilterOption {
  const M3EFilterOption({
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool enabled;
}

/// Connected M3E button group for single-select filters, tabs and view modes.
///
/// Uses the expressive tonal selection colors (selected = secondary,
/// unselected = secondaryContainer). The group is wrapped in a horizontal
/// scroll view because connected M3E groups do not scroll themselves and will
/// otherwise squeeze labels on narrow screens.
class M3EFilterGroup extends StatelessWidget {
  const M3EFilterGroup({
    super.key,
    required this.options,
    required this.selectedIndex,
    this.padding = EdgeInsets.zero,
    this.semanticLabel,
    this.size = M3EButtonSize.sm,
  });

  final List<M3EFilterOption> options;
  final int selectedIndex;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;
  final M3EButtonSize size;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final validIndex = selectedIndex >= 0 && selectedIndex < options.length
        ? selectedIndex
        : null;
    return Padding(
      padding: padding,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.hardEdge,
        child: M3EButtonGroup(
          actions: [
            for (final option in options)
              M3EButtonGroupAction(
                label: Text(option.label),
                semanticLabel: option.label,
                enabled: option.enabled,
              ),
          ],
          type: M3EButtonGroupType.connected,
          shape: M3EButtonShape.round,
          size: size,
          style: M3EButtonStyle.tonal,
          density: M3EButtonGroupDensity.regular,
          selectedIndex: validIndex,
          selectionRequired: true,
          onSelectedIndexChanged: (index) {
            if (index == null || index < 0 || index >= options.length) return;
            options[index].onTap();
          },
          neighborSquish: true,
          haptic: M3EHapticFeedback.light,
          overflow: M3EButtonGroupOverflow.none,
          semanticLabel: semanticLabel,
        ),
      ),
    );
  }
}
