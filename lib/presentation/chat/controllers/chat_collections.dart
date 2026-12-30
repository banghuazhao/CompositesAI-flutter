import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:infrastructure/api_environment.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Local favorites and labels. Only chat IDs and user-created names are saved.
/// Server pins, folder moves and archive status do not change this metadata.
class ChatCollections extends ChangeNotifier {
  static final _writes = <String, Future<void>>{};
  _CollectionData _data = _CollectionData();
  Future<void>? _loading;
  String? _key;
  int _generation = 0;
  bool _disposed = false;

  bool get ready => _key != null;
  int get favoriteCount => _data.favorites.length;
  bool isFavorite(String id) => _data.favorites.contains(id);
  List<String> get labels => List.unmodifiable(_data.labels.keys);
  bool hasLabel(String id, String name) =>
      _data.labels[name.trim()]?.contains(id) ?? false;
  List<String> labelsFor(String id) => [
        for (final entry in _data.labels.entries)
          if (entry.value.contains(id)) entry.key,
      ];

  /// Reset synchronously, including on logout. The VM can call this from a
  /// getter during build, so all notifications must follow an async boundary.
  Future<void> bind(String? owner) {
    if (_disposed) return Future.value();
    _data = _CollectionData();
    _key = null;
    return _loading = _load(owner?.trim() ?? '', ++_generation);
  }

  Future<void> _load(String owner, int generation) async {
    await Future<void>.value();
    if (generation != _generation) return;
    try {
      if (owner.isEmpty) return;
      final environment = await APIEnvironment().getCurrentEnvironment();
      // Avoid putting the raw account identifier in preference keys.
      final scope = const Uuid().v5(Namespace.url.value, '$environment/$owner');
      final key = 'chat.collections.v1.$scope';
      final prefs = await SharedPreferences.getInstance();
      await _writes[key];
      if (generation != _generation) return;
      _data = _CollectionData.read(prefs.getString(key));
      _key = key;
    } catch (_) {
      // Never overwrite unreadable data or expose the previous owner's data.
    } finally {
      if (generation == _generation) notifyListeners();
    }
  }

  Future<bool> setFavorites(Iterable<String> ids, bool value) {
    final targets = _validIds(ids);
    return _change((data) {
      if (targets.isEmpty) return false;
      if (value) {
        data.favorites.addAll(targets);
      } else {
        data.favorites.removeAll(targets);
      }
      return true;
    });
  }

  /// Adding a label to an empty selection creates an empty category.
  /// Removing the final membership keeps that category available for reuse.
  Future<bool> setLabel(Iterable<String> ids, String name, bool value) {
    final targets = _validIds(ids);
    final label = name.trim();
    return _change((data) {
      if (label.isEmpty) return false;
      if (value) {
        (data.labels[label] ??= <String>{}).addAll(targets);
      } else {
        data.labels[label]?.removeAll(targets);
      }
      return true;
    });
  }

  Future<bool> renameLabel(String from, String to) => _change((data) {
        final name = to.trim();
        final members = data.labels.remove(from.trim());
        if (members == null || name.isEmpty || data.labels.containsKey(name)) {
          return false;
        }
        data.labels[name] = members;
        return true;
      });

  Future<bool> deleteLabel(String name) =>
      _change((data) => data.labels.remove(name.trim()) != null);

  Future<bool> removeChat(String id) => _change((data) {
        data.favorites.remove(id);
        for (final members in data.labels.values) {
          members.remove(id);
        }
        return true;
      });

  /// Queue read-modify-write per account, including across VM replacements.
  /// Publish only committed snapshots. A failed write cannot block later saves.
  Future<bool> _change(bool Function(_CollectionData) edit) async {
    final generation = _generation;
    if (!ready) await _loading;
    final key = _key;
    if (generation != _generation || key == null) return false;
    final previous = _writes[key];
    final done = Completer<void>();
    _writes[key] = done.future;
    try {
      if (previous != null) await previous;
      final prefs = await SharedPreferences.getInstance();
      if (generation != _generation) return false;
      final raw = prefs.getString(key);
      final next = _CollectionData.read(raw);
      if (!edit(next)) return false;
      final payload = next.encode();
      if (payload != raw) {
        try {
          final saved = payload == null
              ? await prefs.remove(key)
              : await prefs.setString(key, payload);
          if (!saved) throw StateError('Could not save chat collections');
        } catch (_) {
          // Legacy preferences update their cache before the platform write.
          await prefs.reload();
          return false;
        }
      }
      if (generation != _generation) return false;
      _data = next;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    } finally {
      if (identical(_writes[key], done.future)) _writes.remove(key);
      done.complete();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _key = null;
    _data = _CollectionData();
    super.dispose();
  }
}

Set<String> _validIds(Iterable<String> ids) =>
    ids.where((id) => id.trim().isNotEmpty).toSet();

class _CollectionData {
  final favorites = <String>{};
  final labels = SplayTreeMap<String, Set<String>>(
      (a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  _CollectionData();

  _CollectionData.read(String? raw) {
    if (raw == null) return;
    final stored = jsonDecode(raw) as Map<String, dynamic>;
    favorites.addAll(_validIds((stored['favorites'] as List).cast<String>()));
    for (final entry in (stored['labels'] as Map<String, dynamic>).entries) {
      final name = entry.key.trim();
      if (name.isEmpty) continue;
      (labels[name] ??= <String>{})
          .addAll(_validIds((entry.value as List).cast<String>()));
    }
  }

  String? encode() => favorites.isEmpty && labels.isEmpty
      ? null
      : jsonEncode({
          'favorites': favorites.toList(),
          'labels': {
            for (final entry in labels.entries) entry.key: entry.value.toList(),
          },
        });
}
