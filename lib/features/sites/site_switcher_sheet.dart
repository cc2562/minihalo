import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/app_controller.dart';
import '../../models/halo_session.dart';
import '../../models/halo_site_account.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/halo_image.dart';
import '../../widgets/m3e_dropdown_field.dart';
import '../../widgets/segmented_list.dart';
import '../../widgets/state_views.dart';
import '../auth/auth_screen.dart';

Future<void> showSiteSwitcherSheet(
  BuildContext context, {
  required AppController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.82,
      child: SiteSwitcherSheet(controller: controller),
    ),
  );
}

String? validateSiteUrlInput(String raw) {
  final siteUrl = HaloSession.normalizeSiteUrl(raw);
  final uri = Uri.tryParse(siteUrl);
  if (siteUrl.isEmpty ||
      uri == null ||
      uri.host.isEmpty ||
      (uri.scheme != 'http' && uri.scheme != 'https')) {
    return '请输入有效的 Halo 站点地址，例如 https://blog.example.com';
  }
  return null;
}

/// Prompts for a site URL, warns when the domain is already saved, then runs
/// the official WebView login and switches the app to the new site.
Future<bool> addHaloSiteWithPrompt(
  BuildContext context,
  AppController controller,
) async {
  final siteUrl = await showDialog<String>(
    context: context,
    builder: (_) => const _SiteUrlDialog(),
  );
  if (siteUrl == null || !context.mounted) return false;
  final existing = controller.savedSites.any(
    (site) => site.siteUrl == siteUrl,
  );
  if (existing) {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '该站点已存在',
      message: '该站点已在保存列表中。同一域名在系统 WebView 中共享 Cookie，继续登录将覆盖该站点的登录状态。',
      confirmLabel: '继续登录',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return false;
  }
  final session = await openHaloWebLogin(context, siteUrl);
  if (session == null || !context.mounted) return false;
  await controller.completeLogin(session);
  return true;
}

Future<void> showRemoveSiteOptions(
  BuildContext context, {
  required AppController controller,
  required SavedHaloSite site,
  bool? clearCookiesChoice,
}) async {
  var resolvedClear = clearCookiesChoice;
  if (resolvedClear == null) {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '移除站点',
                        style: Theme.of(sheetContext).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${site.hostLabel} · ${site.preferredName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: const Icon(Icons.list_alt_rounded),
                  title: const Text('仅从列表移除'),
                  subtitle: const Text('不清理该域名的 WebView Cookie'),
                  onTap: () => Navigator.of(sheetContext).pop('remove'),
                ),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  leading: Icon(
                    Icons.cookie_outlined,
                    color: colors.error,
                  ),
                  title: Text(
                    '移除并清除 Cookie',
                    style: TextStyle(color: colors.error),
                  ),
                  subtitle: const Text('仅清理该域名的登录状态，不影响其他站点'),
                  onTap: () => Navigator.of(sheetContext).pop('clear'),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !context.mounted) return;
    resolvedClear = choice == 'clear';
  }
  final clearCookies = resolvedClear;
  if (!context.mounted) return;
  final isActive = controller.activeSiteId == site.id;
  final confirmed = await showAppConfirmDialog(
    context,
    title: clearCookies ? '移除并清除 Cookie？' : '从列表移除站点？',
    message: clearCookies
        ? '将移除 ${site.hostLabel} 并清理该域名的 WebView Cookie，不会影响其他已保存站点。${isActive ? '\n\n它是当前站点，移除后会自动切换到下一个已保存站点或返回登录页。' : ''}'
        : '仅从应用列表中移除 ${site.hostLabel}，不会清理该域名的 WebView Cookie。${isActive ? '\n\n它是当前站点，移除后会自动切换到下一个已保存站点或返回登录页。' : ''}',
    confirmLabel: clearCookies ? '移除并清除' : '移除',
    destructive: clearCookies || isActive,
  );
  if (!confirmed || !context.mounted) return;
  final error = await controller.removeSavedSite(
    site.id,
    clearCookies: clearCookies,
  );
  if (!context.mounted) return;
  if (error != null) {
    showAppSnack(context, error, isError: true);
  } else {
    showAppSnack(
      context,
      clearCookies ? '已移除站点并清除该域名 Cookie' : '已从列表移除站点',
    );
  }
}

class SiteSwitcherSheet extends StatefulWidget {
  const SiteSwitcherSheet({super.key, required this.controller});

  final AppController controller;

  @override
  State<SiteSwitcherSheet> createState() => _SiteSwitcherSheetState();
}

class _SiteSwitcherSheetState extends State<SiteSwitcherSheet> {
  String? _busySiteId;
  bool _adding = false;

  Future<void> _switch(SavedHaloSite site) async {
    if (_busySiteId != null) return;
    if (site.id == widget.controller.activeSiteId) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _busySiteId = site.id);
    final error = await widget.controller.switchSite(site.id);
    if (!mounted) return;
    setState(() => _busySiteId = null);
    if (error != null) {
      showAppSnack(context, error, isError: true);
      return;
    }
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _add() async {
    if (_adding || _busySiteId != null) return;
    setState(() => _adding = true);
    try {
      final added = await addHaloSiteWithPrompt(
        context,
        widget.controller,
      );
      if (!mounted) return;
      if (added && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _remove(SavedHaloSite site, {required bool clearCookies}) async {
    if (_busySiteId != null) return;
    await showRemoveSiteOptions(
      context,
      controller: widget.controller,
      site: site,
      clearCookiesChoice: clearCookies,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final controller = widget.controller;
          final sites = controller.siteManager.sortedSites;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '切换站点',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '不同域名各自保留 Cookie，切换后自动校验登录状态',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: _busySiteId == null
                          ? () => Navigator.of(context).pop()
                          : null,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (sites.isEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 24),
                          child: AppEmptyView(
                            icon: Icons.domain_outlined,
                            title: '还没有保存的站点',
                            message: '添加一个 Halo 站点，之后可以随时一键切换。',
                          ),
                        )
                      else
                        SegmentedList(
                          itemCount: sites.length,
                          gap: 2,
                          itemBuilder: (context, index) {
                            final site = sites[index];
                            final active =
                                site.id == controller.activeSiteId;
                            final busy = _busySiteId == site.id;
                            return _SavedSiteTile(
                              site: site,
                              active: active,
                              busy: busy,
                              onTap: () => _switch(site),
                              onRemove: (clearCookies) => _remove(
                                site,
                                clearCookies: clearCookies,
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _adding || _busySiteId != null ? null : _add,
                      icon: _adding
                          ? const AppInlineLoader(size: 16)
                          : const Icon(Icons.add_rounded, size: 19),
                      label: Text(_adding ? '正在添加站点…' : '添加新站点'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '不同域名的登录状态互不干扰；同一域名的多个账号共享 WebView Cookie，暂不支持同时保持。',
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.4,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SavedSiteTile extends StatelessWidget {
  const _SavedSiteTile({
    required this.site,
    required this.active,
    required this.busy,
    required this.onTap,
    required this.onRemove,
  });

  final SavedHaloSite site;
  final bool active;
  final bool busy;
  final VoidCallback onTap;
  final ValueChanged<bool> onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final avatarUrl = HaloSession.resolveUrl(site.siteUrl, site.avatar);
    final initial = site.preferredName.trim().isEmpty
        ? 'H'
        : String.fromCharCode(site.preferredName.trim().runes.first)
              .toUpperCase();
    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: busy ? null : onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  ClipPath(
                    clipper: const M3EShapeClipper(
                      M3EShapeKind.cookie9Sided,
                    ),
                    child: HaloImage(
                      url: avatarUrl,
                      siteUrl: site.siteUrl,
                      width: 42,
                      height: 42,
                      borderRadius: BorderRadius.zero,
                      backgroundColor: colors.secondaryContainer,
                      fallbackIcon: Icons.person_outline_rounded,
                      fallback: Center(
                        child: Text(
                          initial,
                          style: TextStyle(
                            color: colors.onSecondaryContainer,
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                site.hostLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (active) ...[
                              const SizedBox(width: 6),
                              AppStatusPill(
                                label: '当前',
                                color: colors.primary,
                                dense: true,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${site.preferredName}${site.username?.isNotEmpty == true ? ' · @${site.username}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          site.siteUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10),
            child: AppInlineLoader(size: 18),
          )
        else
          M3EIconMenuButton(
            tooltip: '站点操作',
            icon: Icons.more_horiz_rounded,
            children: [
              M3EMenuEntry(
                label: '仅从列表移除',
                leading: const Icon(Icons.list_alt_rounded, size: 20),
                onPressed: () => onRemove(false),
              ),
              const M3EMenuDivider(),
              M3EMenuEntry(
                label: '移除并清除 Cookie',
                leading: Icon(
                  Icons.cookie_outlined,
                  size: 20,
                  color: colors.error,
                ),
                onPressed: () => onRemove(true),
              ),
            ],
          ),
        const SizedBox(width: 2),
      ],
    );
  }
}

class _SiteUrlDialog extends StatefulWidget {
  const _SiteUrlDialog();

  @override
  State<_SiteUrlDialog> createState() => _SiteUrlDialogState();
}

class _SiteUrlDialogState extends State<_SiteUrlDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final error = validateSiteUrlInput(_controller.text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(HaloSession.normalizeSiteUrl(_controller.text));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      icon: Icon(Icons.add_link_rounded, color: colors.primary),
      title: const Text('添加新站点'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            autocorrect: false,
            onChanged: (_) => setState(() => _error = null),
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              labelText: 'Halo 站点地址',
              hintText: 'https://blog.example.com',
              prefixIcon: Icon(Icons.public_rounded),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '添加后会打开官方登录页，登录成功后保存该站点。',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: colors.onSurfaceVariant,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: colors.error, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(onPressed: _submit, child: const Text('去登录')),
      ],
    );
  }
}
