import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import 'segmented_list.dart';

class AppLoadingView extends StatelessWidget {
  const AppLoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const M3ELoadingIndicator(),
            if (message != null) ...[
              const SizedBox(height: 16),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact M3E morphing loader for buttons, list footers and inline states.
class AppInlineLoader extends StatelessWidget {
  const AppInlineLoader({super.key, this.size = 20, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: FittedBox(
        fit: BoxFit.contain,
        child: M3ELoadingIndicator(
          size: 24,
          color: color,
          semanticLabel: '加载中',
        ),
      ),
    );
  }
}

/// M3E expressive wavy progress bar used for page, WebView and upload progress.
class AppLinearLoader extends StatelessWidget {
  const AppLinearLoader({super.key, this.value, this.color});

  final double? value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return M3EProgressIndicator.linearWavy(
      value: value,
      linearSize: M3EProgressIndicatorSize.s,
      color: color,
    );
  }
}

/// Pull-to-refresh wrapper using the M3E morphing refresh indicator.
class AppRefreshIndicator extends StatelessWidget {
  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.showIndicator = true,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  /// When false, pull-to-refresh keeps working without drawing the circular
  /// indicator, for screens that already show an M3E wavy progress bar.
  final bool showIndicator;

  @override
  Widget build(BuildContext context) {
    if (!showIndicator) {
      return M3ERefreshIndicator.noSpinner(onRefresh: onRefresh, child: child);
    }
    // The default expressive variant uses a transparent container, which only
    // leaves a floating shadow on our surfaces. The contained variant provides
    // the themed primaryContainer background behind the morphing indicator.
    return M3ERefreshIndicator.contained(onRefresh: onRefresh, child: child);
  }
}

class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = '加载失败',
    this.retryLabel = '重试',
    this.compact = false,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;
  final String retryLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        M3EShapeContainer(
          kind: M3EShapeKind.sunny,
          width: compact ? 62 : 84,
          height: compact ? 62 : 84,
          color: colors.errorContainer,
          child: Center(
            child: Icon(
              Icons.cloud_off_rounded,
              size: compact ? 26 : 34,
              color: colors.onErrorContainer,
            ),
          ),
        ),
        SizedBox(height: compact ? 8 : 14),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant, height: 1.45),
        ),
        const SizedBox(height: 16),
        m3eButton(
          label: retryLabel,
          icon: Icons.refresh_rounded,
          onPressed: onRetry,
        ),
      ],
    );
    if (compact) {
      return Padding(padding: const EdgeInsets.all(20), child: content);
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: content,
        ),
      ),
    );
  }
}

class AppEmptyView extends StatelessWidget {
  const AppEmptyView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shapeKind = icon == Icons.search_off_rounded
        ? M3EShapeKind.sunny
        : M3EShapeKind.cookie9Sided;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              M3EShapeContainer(
                kind: shapeKind,
                width: 86,
                height: 86,
                color: colors.primaryContainer,
                child: Center(
                  child: Icon(icon, size: 34, color: colors.onPrimaryContainer),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant, height: 1.45),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 16),
                m3eButton(
                  label: actionLabel!,
                  icon: Icons.add_rounded,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 0, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle!,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class AppStatusPill extends StatelessWidget {
  const AppStatusPill({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.dense = false,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 7 : 8,
        vertical: dense ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 11 : 12, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: dense ? 10.5 : 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
