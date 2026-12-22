import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minihalo/models/halo_session.dart';
import 'package:minihalo/services/auth_storage_service.dart';

class _MemorySecureStorage extends FlutterSecureStorage {
  _MemorySecureStorage([Map<String, String>? initial])
    : data = <String, String>{...?initial};

  final Map<String, String> data;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => data[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      data.remove(key);
    } else {
      data[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    data.remove(key);
  }
}

void main() {
  test('v0.5.0 单站点存储自动迁移为一条已保存站点并保留上次文章', () async {
    final storage = _MemorySecureStorage({
      'halo_site_url': 'https://a.example.com/',
      'halo_username': 'alice',
      'halo_display_name': 'Alice',
      'halo_avatar': '/avatar.png',
      'halo_roles': '["admin","author"]',
      'halo_last_post_name': 'post-legacy',
    });
    final service = AuthStorageService(storage: storage);

    final session = await service.loadSession();
    expect(session, isNotNull);
    expect(session!.siteUrl, 'https://a.example.com');
    expect(session.username, 'alice');
    expect(session.displayName, 'Alice');
    expect(session.avatar, '/avatar.png');
    expect(session.roles, ['admin', 'author']);

    final sites = await service.loadSavedSites();
    expect(sites.length, 1);
    expect(sites.single.siteUrl, 'https://a.example.com');
    expect(sites.single.lastPostName, 'post-legacy');
    expect(await service.loadActiveSiteId(), sites.single.id);
    expect(await service.loadLastPostName(), 'post-legacy');
    expect(storage.data['minihalo_sites_initialized'], 'true');
    expect(storage.data.containsKey('minihalo_saved_sites'), isTrue);
  });

  test('保存、切换站点并按站点独立记录继续编辑文章', () async {
    final storage = _MemorySecureStorage();
    final service = AuthStorageService(storage: storage);

    await service.saveSession(
      const HaloSession(
        siteUrl: 'https://a.example.com',
        username: 'alice',
        displayName: 'Alice',
      ),
    );
    await service.saveLastPostName('post-a');
    await service.saveSession(
      const HaloSession(
        siteUrl: 'https://b.example.com/',
        username: 'bob',
        displayName: 'Bob',
      ),
    );
    await service.saveLastPostName('post-b');

    var sites = await service.loadSavedSites();
    expect(sites.length, 2);
    expect(await service.loadActiveSiteId(), sites[1].id);
    expect((await service.loadSession())!.siteUrl, 'https://b.example.com');
    expect(await service.loadLastPostName(), 'post-b');

    final switched = await service.switchSite(sites[0].id);
    expect(switched?.siteUrl, 'https://a.example.com');
    expect(await service.loadActiveSiteId(), sites[0].id);
    expect((await service.loadSession())!.username, 'alice');
    expect(await service.loadLastPostName(), 'post-a');
    await service.saveLastPostName('post-a-2');

    sites = await service.loadSavedSites();
    final second = sites.firstWhere((site) => site.siteUrl.contains('b.'));
    expect(second.lastPostName, 'post-b');
    expect(sites.first.lastPostName, 'post-a-2');

    // Re-login to the same domain updates the existing entry instead of duplicating.
    await service.saveSession(
      const HaloSession(
        siteUrl: 'https://a.example.com',
        username: 'alice',
        displayName: 'Alice Updated',
      ),
    );
    sites = await service.loadSavedSites();
    expect(sites.length, 2);
    expect(
      sites.firstWhere((site) => site.siteUrl == 'https://a.example.com').displayName,
      'Alice Updated',
    );
    expect(
      sites.firstWhere((site) => site.siteUrl == 'https://a.example.com').lastPostName,
      'post-a-2',
    );
  });

  test('退出登录只移除当前站点并保留其他站点的 Cookie 记录', () async {
    final storage = _MemorySecureStorage();
    final service = AuthStorageService(storage: storage);
    await service.saveSession(
      const HaloSession(siteUrl: 'https://a.example.com', username: 'alice'),
    );
    await service.saveSession(
      const HaloSession(siteUrl: 'https://b.example.com', username: 'bob'),
    );
    final sites = await service.loadSavedSites();

    await service.removeSavedSite(sites[1].id);
    expect(await service.loadActiveSiteId(), sites[0].id);
    expect((await service.loadSession())!.siteUrl, 'https://a.example.com');
    expect((await service.loadSavedSites()).length, 1);

    await service.clearSession(keepSiteUrl: true);
    expect(await service.loadSession(), isNull);
    expect(await service.loadActiveSiteId(), isNull);
    expect(await service.loadSavedSites(), isEmpty);
    expect(await service.loadLastSiteUrl(), 'https://a.example.com');
    // The migration flag prevents the leftover login URL from reappearing as a site.
    expect(await service.loadSession(), isNull);
  });
}
