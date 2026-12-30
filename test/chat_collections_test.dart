import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:infrastructure/api_environment.dart';
import 'package:shared_preferences/shared_preferences.dart';
// Exercise the plugin's real cache with delayed or failing platform writes.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:swiftcomp/presentation/chat/controllers/chat_collections.dart';

class _Preferences extends InMemorySharedPreferencesStore {
  _Preferences() : super.withData({});

  final started = Completer<void>();
  Completer<bool>? pending;
  bool failRead = false;
  bool failWrite = false;

  @override
  Future<Map<String, Object>> getAll() {
    if (failRead) throw StateError('read failed');
    return super.getAll();
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!started.isCompleted) started.complete();
    if (failWrite) throw StateError('write failed');
    if (pending != null && !await pending!.future) return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferencesStorePlatform platform;
  late _Preferences storage;
  late ChatCollections store;
  const owner = 'email:owner@example.test';

  setUp(() {
    platform = SharedPreferencesStorePlatform.instance;
    SharedPreferences.setMockInitialValues({});
    storage = _Preferences();
    SharedPreferencesStorePlatform.instance = storage;
    store = ChatCollections();
  });
  tearDown(() {
    store.dispose();
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = platform;
  });

  test('favorites and multiple labels persist independently of selection',
      () async {
    await store.bind(owner);
    expect(store.ready, isTrue);
    final selected = ['a', 'a', 'b', ' '];
    final pending = store.setFavorites(selected, true);
    selected.clear();
    expect(await pending, isTrue);
    expect(store.favoriteCount, 2);
    await store.setLabel(['a', 'b'], '  Wing  ', true);
    await store.setLabel(['c'], 'wing', true);
    await store.setLabel(['a'], 'Draft', true);
    await store.setLabel([], '计算', true);
    await store.setFavorites(['b'], false);

    final next = ChatCollections();
    addTearDown(next.dispose);
    await next.bind(owner);
    expect(next.labels, ['Draft', 'Wing', '计算']);
    expect(next.labelsFor('a'), ['Draft', 'Wing']);
    expect(next.labelsFor('c'), ['Wing']);
    expect(next.hasLabel('b', ' WING '), isTrue);
    expect(next.isFavorite('a'), isTrue);
    expect(next.isFavorite('b'), isFalse);
    expect((await storage.getAll()).keys.single, isNot(contains(owner)));
  });

  test('renames preserve members and reject empty or conflicting names',
      () async {
    await store.bind(owner);
    expect(await store.setLabel(['a'], ' ', true), isFalse);
    await store.setLabel(['a', 'b'], 'Lab', true);
    await store.setLabel(['a'], 'Tests', true);
    expect(await store.renameLabel('lab', 'tests'), isFalse);
    expect(await store.renameLabel('lab', '  '), isFalse);
    expect(await store.renameLabel('unknown', 'New'), isFalse);
    expect(store.labels, ['Lab', 'Tests']);
    expect(await store.renameLabel('lab', 'LAB'), isTrue);
    expect(await store.renameLabel('lab', '  Models  '), isTrue);
    await store.setLabel(['a'], 'tests', false);
    expect(store.labels, ['Models', 'Tests']);
    expect(store.labelsFor('a'), ['Models']);
    expect(store.labelsFor('b'), ['Models']);
  });

  test('chat and category deletion affect only their intended memberships',
      () async {
    await store.bind(owner);
    await store.setFavorites(['a', 'b'], true);
    await store.setLabel(['a', 'b'], 'Lab', true);
    await store.setLabel(['a', 'b'], 'Test', true);
    await store.deleteLabel(' TEST ');
    await store.removeChat('a');
    await store.bind(owner);
    expect(store.isFavorite('a'), isFalse);
    expect(store.isFavorite('b'), isTrue);
    expect(store.labels, ['Lab']);
    expect(store.labelsFor('a'), isEmpty);
    expect(store.labelsFor('b'), ['Lab']);
  });

  test('logout clears immediately and a late bind cannot restore another owner',
      () async {
    var changes = 0;
    store.addListener(() => changes++);
    expect(await store.setFavorites(['a'], true), isFalse);
    await store.bind(owner);
    await store.setFavorites(['a'], true);
    await store.setLabel(['a'], 'Private', true);
    changes = 0;
    final logout = store.bind(null);
    expect(store.ready, isFalse);
    expect(store.favoriteCount, 0);
    expect(store.labels, isEmpty);
    expect(changes, 0);
    await logout;
    final previous = store.bind(owner);
    final attempt = store.setLabel(['a'], 'Old', true);
    await store.bind('id:other');
    await previous;
    expect(await attempt, isFalse);
    expect(store.labels, isEmpty);
    expect(store.favoriteCount, 0);
    await store.bind(owner);
    expect(store.labels, ['Private']);
    expect(store.isFavorite('a'), isTrue);
  });

  test('same user has separate development and production collections',
      () async {
    final environment = APIEnvironment();
    await store.bind(owner);
    await store.setFavorites(['a'], true);
    await environment.setEnvironment('development');
    await store.bind(owner);
    expect(store.favoriteCount, 0);
    await store.setLabel(['a'], 'Dev', true);
    await environment.setEnvironment('production');
    await store.bind(owner);
    expect(store.labels, isEmpty);
    expect(store.isFavorite('a'), isTrue);
  });

  test('queued edits after bind and concurrent stores preserve each change',
      () async {
    final other = ChatCollections();
    addTearDown(other.dispose);
    await other.bind(owner);
    final load = store.bind(owner);
    final result = await Future.wait([
      store.setFavorites(['a', 'b'], true),
      store.setFavorites(['b'], false),
      other.setLabel(['a', 'b'], 'Lab', true),
      other.setFavorites(['c'], true),
    ]);
    await load;
    expect(result, everyElement(isTrue));
    await store.bind(owner);
    expect(store.isFavorite('a'), isTrue);
    expect(store.isFavorite('b'), isFalse);
    expect(store.isFavorite('c'), isTrue);
    expect(store.labelsFor('a'), ['Lab']);
  });

  test('switching accounts isolates an in-flight write and skips queued edits',
      () async {
    await store.bind(owner);
    storage.pending = Completer<bool>();
    final first = store.setFavorites(['a'], true);
    await storage.started.future;
    final queued = store.setLabel(['a'], 'Private', true);
    await store.bind('id:other');
    storage.pending!.complete(true);
    expect(await first, isFalse);
    expect(await queued, isFalse);
    expect(store.favoriteCount, 0);
    expect(store.labels, isEmpty);
    await store.bind(owner);
    expect(store.labels, isEmpty);
    expect(store.isFavorite('a'), isTrue);
  });

  test('failed platform writes roll back the cache and subsequent saves work',
      () async {
    await store.bind(owner);
    storage.failWrite = true;
    expect(await store.setFavorites(['a'], true), isFalse);
    expect(store.favoriteCount, 0);
    storage.failWrite = false;
    storage.pending = Completer<bool>()..complete(false);
    expect(await store.setLabel(['a'], 'Invalid', true), isFalse);
    storage.pending = null;
    expect(await store.setFavorites(['b'], true), isTrue);
    await store.bind(owner);
    expect(store.isFavorite('a'), isFalse);
    expect(store.isFavorite('b'), isTrue);
    expect(store.labels, isEmpty);
  });

  test('unavailable storage and corrupted payloads cannot overwrite data',
      () async {
    storage.failRead = true;
    await store.bind(owner);
    expect(store.ready, isFalse);
    expect(await store.setFavorites(['a'], true), isFalse);
    storage.failRead = false;
    await store.bind(owner);
    expect(await store.setFavorites(['a'], true), isTrue);
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getKeys().single;
    await prefs.setString(key, '{bad json');
    await store.bind(owner);
    expect(store.ready, isFalse);
    expect(await store.setLabel([], 'Unsafe', true), isFalse);
    expect(prefs.getString(key), '{bad json');
  });
}
