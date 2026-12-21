import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/editor_target.dart';
import '../models/halo_local_draft.dart';
import '../utils/json_parse.dart';

class LocalDraftService {
  LocalDraftService({SharedPreferences? preferences}) : _prefs = preferences;

  static const String _prefix = 'minihalo_local_draft::';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<void> save(LocalDraftBackup draft) async {
    final prefs = await _instance();
    await prefs.setString(
      '$_prefix${LocalDraftBackup.keyFor(siteUrl: draft.siteUrl, targetType: draft.targetType, name: draft.name)}',
      jsonEncode(draft.toJson()),
    );
  }

  Future<LocalDraftBackup?> load({
    required String siteUrl,
    required EditorTargetType targetType,
    required String name,
  }) async {
    final prefs = await _instance();
    final key =
        '$_prefix${LocalDraftBackup.keyFor(siteUrl: siteUrl, targetType: targetType, name: name)}';
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return LocalDraftBackup.tryParse(jsonMap(decoded));
    } catch (_) {
      return null;
    }
  }

  Future<void> remove({
    required String siteUrl,
    required EditorTargetType targetType,
    required String name,
  }) async {
    final prefs = await _instance();
    await prefs.remove(
      '$_prefix${LocalDraftBackup.keyFor(siteUrl: siteUrl, targetType: targetType, name: name)}',
    );
  }

  Future<List<LocalDraftBackup>> listAll() async {
    final prefs = await _instance();
    final result = <LocalDraftBackup>[];
    for (final key in prefs.getKeys()) {
      if (!key.startsWith(_prefix)) continue;
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final parsed = LocalDraftBackup.tryParse(jsonMap(decoded));
        if (parsed != null) result.add(parsed);
      } catch (_) {
        // Ignore a damaged backup entry so other drafts remain recoverable.
      }
    }
    result.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return result;
  }

  Future<int> count() async => (await listAll()).length;

  /// Removes synced drafts and backups older than [maxAge].
  Future<int> clearSyncedAndExpired({
    Duration maxAge = const Duration(days: 7),
    DateTime? now,
  }) async {
    final prefs = await _instance();
    final current = now ?? DateTime.now();
    var removed = 0;
    for (final key in prefs.getKeys().toList()) {
      if (!key.startsWith(_prefix)) continue;
      final raw = prefs.getString(key);
      var shouldRemove = false;
      if (raw == null || raw.isEmpty) {
        shouldRemove = true;
      } else {
        try {
          final decoded = jsonDecode(raw);
          final parsed = decoded is Map
              ? LocalDraftBackup.tryParse(jsonMap(decoded))
              : null;
          if (parsed == null) {
            shouldRemove = true;
          } else {
            final expired = current.difference(parsed.savedAt) > maxAge;
            shouldRemove = parsed.synced || expired;
          }
        } catch (_) {
          shouldRemove = true;
        }
      }
      if (shouldRemove) {
        await prefs.remove(key);
        removed++;
      }
    }
    return removed;
  }

  Future<void> clearAll() async {
    final prefs = await _instance();
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(_prefix)) await prefs.remove(key);
    }
  }
}
