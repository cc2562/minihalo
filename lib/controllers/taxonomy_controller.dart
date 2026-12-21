import 'package:material_ui/material_ui.dart' show ChangeNotifier;

import '../models/halo_taxonomy.dart';
import '../services/halo_api.dart';

class TaxonomyController extends ChangeNotifier {
  TaxonomyController({required this.api});

  final HaloApi api;

  List<HaloCategory> categories = const [];
  List<HaloTag> tags = const [];
  bool loading = false;
  bool initialized = false;
  String? error;
  bool mutating = false;
  String? mutationError;

  int _generation = 0;
  bool _disposed = false;

  bool get refreshing => loading && initialized;

  Future<void> ensureLoaded() async {
    if (initialized || loading) return;
    await load();
  }

  Future<void> refresh() => load();

  Future<void> load() async {
    if (_disposed) return;
    final generation = ++_generation;
    loading = true;
    error = null;
    _notify();
    try {
      final results = await Future.wait<dynamic>([
        api.fetchCategories(),
        api.fetchTags(),
      ]);
      if (generation != _generation || _disposed) return;
      categories = results[0] as List<HaloCategory>;
      tags = results[1] as List<HaloTag>;
      initialized = true;
    } catch (e) {
      if (generation == _generation && !_disposed) {
        error = e.toString();
      }
    } finally {
      if (generation == _generation && !_disposed) {
        loading = false;
        _notify();
      }
    }
  }

  Future<bool> createCategory(HaloCategoryInput input) {
    return _runMutation(() async {
      final created = await api.createCategory(input);
      categories = <HaloCategory>[...categories, created];
    });
  }

  Future<bool> updateCategory(String name, HaloCategoryInput input) {
    return _runMutation(() async {
      final updated = await api.updateCategory(name, input);
      categories = categories
          .map((item) => item.name == name ? updated : item)
          .toList(growable: false);
    });
  }

  Future<bool> deleteCategory(String name) {
    return _runMutation(() async {
      await api.deleteCategory(name);
      categories = categories
          .where((item) => item.name != name)
          .toList(growable: false);
    });
  }

  Future<bool> createTag(HaloTagInput input) {
    return _runMutation(() async {
      final created = await api.createTag(input);
      tags = <HaloTag>[...tags, created];
    });
  }

  Future<bool> updateTag(String name, HaloTagInput input) {
    return _runMutation(() async {
      final updated = await api.updateTag(name, input);
      tags = tags
          .map((item) => item.name == name ? updated : item)
          .toList(growable: false);
    });
  }

  Future<bool> deleteTag(String name) {
    return _runMutation(() async {
      await api.deleteTag(name);
      tags = tags.where((item) => item.name != name).toList(growable: false);
    });
  }

  Future<bool> _runMutation(Future<void> Function() action) async {
    if (mutating || _disposed) return false;
    mutating = true;
    mutationError = null;
    _notify();
    try {
      await action();
      return true;
    } catch (e) {
      mutationError = e.toString();
      return false;
    } finally {
      mutating = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
