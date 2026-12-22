import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

class SegmentedList extends StatelessWidget {
  const SegmentedList({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.onTap,
    this.onLongPress,
    this.selectedIndex,
    this.gap = 2,
    this.padding = EdgeInsets.zero,
    this.backgroundColor,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ValueChanged<int>? onTap;
  final ValueChanged<int>? onLongPress;
  final int? selectedIndex;
  final double gap;
  final EdgeInsetsGeometry padding;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    if (itemCount == 0) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < itemCount; index++) ...[
            if (index > 0) SizedBox(height: gap),
            SegmentedSurface(
              radius: segmentRadiusFor(index, itemCount),
              selected: selectedIndex == index,
              backgroundColor: backgroundColor,
              onTap: onTap == null ? null : () => onTap!(index),
              onLongPress: onLongPress == null
                  ? null
                  : () => onLongPress!(index),
              child: itemBuilder(context, index),
            ),
          ],
        ],
      ),
    );
  }
}

BorderRadius segmentRadiusFor(int index, int itemCount) {
  if (itemCount <= 1) return BorderRadius.circular(16);
  const outer = Radius.circular(16);
  const inner = Radius.circular(4);
  if (index == 0) {
    return const BorderRadius.only(
      topLeft: outer,
      topRight: outer,
      bottomLeft: inner,
      bottomRight: inner,
    );
  }
  if (index == itemCount - 1) {
    return const BorderRadius.only(
      topLeft: inner,
      topRight: inner,
      bottomLeft: outer,
      bottomRight: outer,
    );
  }
  return const BorderRadius.all(inner);
}

class SegmentedSurface extends StatefulWidget {
  const SegmentedSurface({
    super.key,
    required this.radius,
    required this.selected,
    required this.child,
    this.backgroundColor,
    this.onTap,
    this.onLongPress,
  });

  final BorderRadius radius;
  final bool selected;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  State<SegmentedSurface> createState() => _SegmentedSurfaceState();
}

class _SegmentedSurfaceState extends State<SegmentedSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final restingRadius = widget.radius;
    final activeRadius = widget.selected
        ? BorderRadius.circular(16)
        : restingRadius;
    final radius = _pressed ? BorderRadius.circular(16) : activeRadius;
    final color =
        widget.backgroundColor ??
        (widget.selected
            ? colorScheme.secondaryContainer
            : colorScheme.surfaceContainerLow);

    return AnimatedScale(
      scale: _pressed ? 0.985 : 1,
      duration: const Duration(milliseconds: 140),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutBack,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: color, borderRadius: radius),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            onHighlightChanged: (pressed) {
              if (_pressed == pressed) return;
              setState(() => _pressed = pressed);
            },
            borderRadius: radius,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// A small tactile wrapper for toolbar/action buttons.
class PressableSurface extends StatefulWidget {
  const PressableSurface({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.backgroundColor,
    this.pressedBackgroundColor,
    this.padding = const EdgeInsets.all(8),
    this.semanticLabel,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? pressedBackgroundColor;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;
  final bool enabled;

  @override
  State<PressableSurface> createState() => _PressableSurfaceState();
}

class _PressableSurfaceState extends State<PressableSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = widget.enabled && widget.onTap != null;
    final radius = _pressed ? BorderRadius.circular(18) : widget.borderRadius;
    final pressedColor =
        widget.pressedBackgroundColor ?? colorScheme.secondaryContainer;
    return AnimatedScale(
      scale: _pressed && active ? 0.965 : 1,
      duration: const Duration(milliseconds: 150),
      curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
      child: Semantics(
        button: active,
        label: widget.semanticLabel,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOutBack,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color:
                widget.backgroundColor ??
                (_pressed && active ? pressedColor : Colors.transparent),
            borderRadius: radius,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: active ? widget.onTap : null,
              onLongPress: active ? widget.onLongPress : null,
              onHighlightChanged: (pressed) {
                if (_pressed == pressed) return;
                setState(() => _pressed = pressed);
              },
              borderRadius: radius,
              child: Padding(padding: widget.padding, child: widget.child),
            ),
          ),
        ),
      ),
    );
  }
}

M3EButton m3eButton({
  required String label,
  required VoidCallback? onPressed,
  IconData? icon,
  M3EButtonStyle style = M3EButtonStyle.filled,
  M3EButtonSize size = M3EButtonSize.sm,
}) {
  return M3EButton(
    onPressed: onPressed,
    label: Text(label),
    icon: icon == null ? null : Icon(icon, size: 18),
    style: style,
    size: size,
  );
}
