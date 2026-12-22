import 'package:in_app_webview_flutter/flutter_inappwebview.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_controller.dart';
import '../../app/app_theme.dart';
import '../../models/halo_session.dart';
import '../../services/settings_storage_service.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/halo_image.dart';
import '../../widgets/m3e_filter_group.dart';
import '../../widgets/segmented_list.dart';
import '../browser/in_app_browser_screen.dart';
import '../sites/site_switcher_sheet.dart';

const String kMiniHaloVersion = '0.8.0+8';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _backupCount = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshBackupCount();
  }

  Future<void> _refreshBackupCount() async {
    try {
      final count = await widget.controller.localDrafts.count();
      if (mounted) setState(() => _backupCount = count);
    } catch (_) {
      if (mounted) setState(() => _backupCount = 0);
    }
  }

  Future<void> _updatePreferences(EditorPreferences next) {
    return widget.controller.updateEditorPreferences(next);
  }

  Future<void> _openSite() async {
    final session = widget.controller.session;
    if (session == null || !mounted) return;
    await openInAppBrowser(
      context,
      url: session.siteUrl,
      title: session.hostLabel,
    );
  }

  Future<void> _logout() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '退出登录？',
      message: '退出后会清除本机的登录会话与 Cookie，下次需要重新登录站点。本地草稿备份会保留。',
      confirmLabel: '退出登录',
      destructive: true,
    );
    if (!confirmed) return;
    await widget.controller.logout();
  }

  Future<void> _clearLocalBackups() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final removed = await widget.controller.localDrafts
          .clearSyncedAndExpired();
      await _refreshBackupCount();
      if (!mounted) return;
      showAppSnack(
        context,
        removed > 0 ? '已清理 $removed 份已同步或过期备份' : '没有需要清理的本地备份',
      );
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '清理本地备份失败：$e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearWebCache() async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '清理 WebView 页面缓存？',
      message: '仅清理网页资源缓存，不会清除 Cookie、登录状态、设置或本地草稿备份。下次打开编辑器时会重新加载资源。',
      confirmLabel: '清理缓存',
    );
    if (!confirmed || !mounted) return;
    try {
      await InAppWebViewController.clearAllCache(includeDiskFiles: true);
      if (mounted) {
        showAppSnack(context, '页面缓存已清理，登录状态保持不变');
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, '清理缓存失败：$e', isError: true);
      }
    }
  }

  Future<void> _openSiteSwitcher() async {
    await showSiteSwitcherSheet(context, controller: widget.controller);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final session = controller.session;
        final prefs = controller.editorPreferences;
        if (session == null) {
          return const Scaffold(body: SizedBox.shrink());
        }
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 36),
            children: [
              const _SectionHeader(title: '账号与站点'),
              _buildAccountSection(context, session),
              const SizedBox(height: 22),
              const _SectionHeader(title: '主题配色'),
              _buildThemeColorSection(context),
              const SizedBox(height: 22),
              const _SectionHeader(title: '编辑器偏好'),
              SegmentedList(
                itemCount: 4,
                itemBuilder: (context, index) {
                  switch (index) {
                    case 0:
                      return SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        title: const Text('自动保存草稿'),
                        subtitle: const Text('编辑停顿后自动保存；关闭后仅手动保存'),
                        value: prefs.autoSaveEnabled,
                        onChanged: (value) => _updatePreferences(
                          prefs.copyWith(autoSaveEnabled: value),
                        ),
                      );
                    case 1:
                      final intervals = const [8, 15, 30];
                      final selected = intervals.indexOf(
                        prefs.autoSaveIntervalSeconds,
                      );
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '自动保存间隔',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                color: prefs.autoSaveEnabled
                                    ? null
                                    : Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              prefs.autoSaveEnabled
                                  ? '仅在编辑器已就绪且存在未保存修改时触发'
                                  : '开启自动保存后可调整间隔',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 10),
                            M3EFilterGroup(
                              selectedIndex: selected >= 0 ? selected : 1,
                              semanticLabel: '自动保存间隔',
                              options: [
                                for (final seconds in intervals)
                                  M3EFilterOption(
                                    label: '$seconds 秒',
                                    enabled: prefs.autoSaveEnabled,
                                    onTap: () {
                                      if (!prefs.autoSaveEnabled) return;
                                      _updatePreferences(
                                        prefs.copyWith(
                                          autoSaveIntervalSeconds: seconds,
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    case 2:
                      return SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                        ),
                        title: const Text('默认启用移动端去壳模式'),
                        subtitle: const Text('隐藏控制台导航与多余外壳；预览弹窗仍保持居中'),
                        value: prefs.strippedByDefault,
                        onChanged: (value) => _updatePreferences(
                          prefs.copyWith(strippedByDefault: value),
                        ),
                      );
                    default:
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Row(
                          children: [
                            const Icon(Icons.bug_report_outlined, size: 21),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    '开发者诊断',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '编辑器「更多」菜单中始终保留诊断入口',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                  }
                },
              ),
              const SizedBox(height: 22),
              const _SectionHeader(title: '本地草稿备份'),
              SegmentedList(
                itemCount: 2,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Row(
                        children: [
                          const Icon(Icons.offline_pin_outlined, size: 21),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '未同步草稿备份',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _backupCount > 0
                                      ? '当前保存了 $_backupCount 份本地备份，重新打开对应文章时会提示恢复'
                                      : '当前没有本地草稿备份；编辑未保存内容会自动缓存到本机',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$_backupCount',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    leading: const Icon(Icons.cleaning_services_outlined),
                    title: const Text('清理已同步 / 过期备份'),
                    subtitle: const Text('保留仍可能未同步的近期备份'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _busy ? null : _clearLocalBackups,
                  );
                },
              ),
              const SizedBox(height: 22),
              const _SectionHeader(title: '存储与调试'),
              SegmentedList(
                itemCount: 1,
                itemBuilder: (context, index) {
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    leading: const Icon(Icons.cached_rounded),
                    title: const Text('清理 WebView 页面缓存'),
                    subtitle: const Text('不会清除 Cookie 与登录状态'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _clearWebCache,
                  );
                },
              ),
              const SizedBox(height: 22),
              const _SectionHeader(title: '关于'),
              SegmentedList(
                itemCount: 3,
                itemBuilder: (context, index) {
                  final colors = Theme.of(context).colorScheme;
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.auto_stories_rounded,
                              color: colors.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'MiniHalo',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '版本 $kMiniHaloVersion',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  if (index == 1) {
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                      ),
                      leading: const Icon(Icons.hub_outlined),
                      title: const Text('目标 Halo 版本'),
                      subtitle: const Text('Halo 2.28.1 控制台 API · Cookie 会话认证'),
                    );
                  }
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                    leading: const Icon(Icons.description_outlined),
                    title: const Text('更新日志'),
                    subtitle: const Text('详见仓库根目录 CHANGELOG.md'),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThemeColorSection(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final colorPrefs = widget.controller.colorPreferences;
    final useDynamic = colorPrefs.useDynamicColor;
    final selectedKey = colorPrefs.seedColorKey;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedList(
          itemCount: 1,
          itemBuilder: (context, _) {
            return SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 2,
              ),
              secondary: Icon(
                Icons.wallpaper_rounded,
                color: useDynamic ? colors.primary : colors.onSurfaceVariant,
              ),
              title: const Text(
                '跟随系统壁纸取色',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                '开启后使用 Android 动态配色；关闭则使用下方预设色',
                style: TextStyle(fontSize: 11.5),
              ),
              value: useDynamic,
              onChanged: (value) {
                widget.controller.updateColorPreferences(
                  colorPrefs.copyWith(useDynamicColor: value),
                );
              },
            );
          },
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final preset in kMiniHaloThemePresets)
                _ThemeColorSwatch(
                  preset: preset,
                  selected: !useDynamic && selectedKey == preset.key,
                  onTap: () {
                    widget.controller.updateColorPreferences(
                      colorPrefs.copyWith(
                        useDynamicColor: false,
                        seedColorKey: preset.key,
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAccountSection(BuildContext context, HaloSession session) {
    final colors = Theme.of(context).colorScheme;
    return SegmentedList(
      itemCount: 4,
      itemBuilder: (context, index) {
        switch (index) {
          case 0:
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              child: Row(
                children: [
                  HaloImage(
                    url: session.resolvedAvatarUrl,
                    siteUrl: session.siteUrl,
                    width: 46,
                    height: 46,
                    borderRadius: BorderRadius.circular(23),
                    fallbackIcon: Icons.person_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.preferredName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          session.hostLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (session.username?.isNotEmpty == true) ...[
                          const SizedBox(height: 1),
                          Text(
                            '@${session.username}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          case 1:
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: const Icon(Icons.open_in_new_rounded),
              title: const Text('访问站点主页'),
              subtitle: Text(
                session.siteUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _openSite,
            );
          case 2:
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: const Icon(Icons.switch_account_outlined),
              title: const Text('站点管理'),
              subtitle: const Text('查看已保存站点、切换或清理站点 Cookie'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _openSiteSwitcher,
            );
          default:
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: Icon(Icons.logout_rounded, color: colors.error),
              title: Text('退出登录', style: TextStyle(color: colors.error)),
              onTap: _logout,
            );
        }
      },
    );
  }
}

class _ThemeColorSwatch extends StatelessWidget {
  const _ThemeColorSwatch({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final MiniHaloThemePreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '${preset.label}主题色',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 58,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedScale(
                scale: selected ? 1.08 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: ClipPath(
                  clipper: M3EShapeClipper(
                    selected ? M3EShapeKind.cookie9Sided : M3EShapeKind.circle,
                  ),
                  child: Container(
                    width: 44,
                    height: 44,
                    color: preset.seedColor,
                    alignment: Alignment.center,
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 22,
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                preset.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
