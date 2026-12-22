import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

class M3EDropdownOption<T> {
  const M3EDropdownOption({required this.value, required this.label});

  final T value;
  final String label;
}

/// Shared single-select field built on [M3EDropdownMenu] with MiniHalo's
/// compact field metrics and M3E outer/inner item radii.
class M3EDropdownField<T> extends StatefulWidget {
  const M3EDropdownField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.hintText,
    this.prefixIcon,
    this.enabled = true,
    this.compact = false,
  });

  final String label;
  final T value;
  final List<M3EDropdownOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? hintText;
  final Widget? prefixIcon;
  final bool enabled;
  final bool compact;

  @override
  State<M3EDropdownField<T>> createState() => _M3EDropdownFieldState<T>();
}

class _M3EDropdownFieldState<T> extends State<M3EDropdownField<T>> {
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final items = <M3EDropdownItem<T>>[
      for (final option in widget.options)
        M3EDropdownItem<T>(
          label: option.label,
          value: option.value,
          selected: option.value == widget.value,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 5),
            child: Text(
              widget.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
        M3EDropdownMenu<T>(
          items: items,
          singleSelect: true,
          showChipAnimation: false,
          enabled: widget.enabled && widget.options.isNotEmpty,
          containerRadius: 16,
          haptic: M3EHapticFeedback.light,
          fieldStyle: M3EDropdownFieldStyle(
            hintText: widget.hintText ?? '请选择${widget.label}',
            prefixIcon: widget.prefixIcon,
            padding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: widget.compact ? 9 : 12,
            ),
            borderRadius: BorderRadius.circular(widget.compact ? 12 : 14),
            selectedBorderRadius: 8,
            border: BorderSide(color: colors.outlineVariant, width: 0.8),
            focusedBorder: BorderSide(color: colors.primary, width: 1.2),
            errorBorder: BorderSide(color: colors.error, width: 1.2),
          ),
          dropdownStyle: const M3EDropdownPanelStyle(
            maxHeight: 280,
            contentPadding: EdgeInsets.all(6),
            containerRadius: 16,
          ),
          itemStyle: const M3EDropdownItemStyle(
            outerRadius: 12,
            innerRadius: 4,
            itemGap: 2,
            itemPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          ),
          onSelectionChanged: (selected) {
            if (selected.isEmpty) {
              // Single-select fields keep their value when the current item is
              // tapped again; rebuild with the prop-selected item restored.
              if (mounted) setState(() {});
              return;
            }
            final next = selected.first.value;
            if (next != widget.value) widget.onChanged(next);
          },
        ),
      ],
    );
  }
}

/// Shared icon button that opens an anchored [M3EMenu] in the M3E vertical
/// menu style (grouped surfaces, expressive item gaps and spring motion).
class M3EIconMenuButton extends StatelessWidget {
  const M3EIconMenuButton({
    super.key,
    required this.tooltip,
    required this.children,
    this.icon = Icons.more_vert_rounded,
  });

  final String tooltip;
  final List<M3EMenuNode> children;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return M3EMenu(
      position: M3EMenuAnchorPosition.bottomEnd,
      anchorBuilder: (context, open) => IconButton(
        tooltip: tooltip,
        onPressed: open,
        icon: Icon(icon),
      ),
      children: children,
    );
  }
}
