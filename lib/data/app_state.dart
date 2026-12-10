import 'guest_agent.dart';

import 'package:flutter/foundation.dart';

import 'agent_mortgage_fixture.dart';
import 'agent_mortgage_transport.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/catalog.dart';
import 'models.dart';
import 'repository.dart';

class AppState extends ChangeNotifier {
  AppState({required this.repository, required this.mock});
  final YoujuRepository repository;
  final bool mock;
  bool get mortgageHttpEnabled =>
      kDebugMode &&
      const bool.fromEnvironment('YOUJU_AGENT_HTTP_FIXTURE') &&
      mock &&
      repository is DevelopmentRepository;
  AgentMortgageTransport? _mortgageHttp;
  bool get mortgageFixtureEnabled =>
      kDebugMode &&
      (const bool.fromEnvironment('YOUJU_AGENT_MORTGAGE_FIXTURE') ||
          mortgageHttpEnabled) &&
      mock &&
      repository is DevelopmentRepository;
  AgentMortgageFixture? get mortgageFixture => mortgageHttpEnabled
      ? (_mortgageHttp ??= AgentMortgageTransport())
      : mortgageFixtureEnabled
      ? (repository as DevelopmentRepository).mortgageFixture
      : null;
  String get _historyKey =>
      mortgageFixtureEnabled ? mortgageFixtureHistoryKey : '${_prefix}history';
  bool get testBackend =>
      repository is ApiRepository &&
      (repository as ApiRepository).client.testBackend;
  String get dataLabel => mock
      ? 'DEVELOPMENT MOCK · 合成样例，非真实房源'
      : testBackend
      ? '测试 API · 数据以服务器返回为准'
      : 'API 数据';
  ThemeMode theme = ThemeMode.system;
  String language = 'zh-Hans';
  Locale get locale => switch (language) {
    'en' => const Locale('en'),
    'zh-Hant' => const Locale.fromSubtags(
      languageCode: 'zh',
      scriptCode: 'Hant',
    ),
    _ => const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  };
  final Set<String> favorites = {};
  final List<Watchlist> watchlists = [Watchlist('default', '收藏', {})];
  void saveWatchlists(List<Watchlist> next) {
    watchlists
      ..clear()
      ..addAll(next);
    favorites
      ..clear()
      ..addAll(next.expand((folder) => folder.ids));
    persist();
  }

  final List<Conversation> conversations = [];
  String? storageError;
  Future<void> _writes = Future.value();
  final _prefs = SharedPreferencesAsync();
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    _mortgageHttp?.dispose();
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  String get _prefix => mock
      ? 'youju.dev.'
      : testBackend
      ? 'youju.test.${(repository as ApiRepository).client.baseUrl}.'
      : 'youju.';
  Future<void> restore() async {
    try {
      favorites.addAll(await _prefs.getStringList('${_prefix}favorites') ?? []);
      final folders = await _prefs.getString('${_prefix}watchlists');
      if (folders != null) {
        watchlists
          ..clear()
          ..addAll(
            (jsonDecode(folders) as List).map(
              (v) => Watchlist(
                v['id'] as String,
                v['name'] as String,
                Set<String>.from(v['ids'] as List),
              ),
            ),
          );
        favorites
          ..clear()
          ..addAll(watchlists.expand((folder) => folder.ids));
      } else {
        watchlists.first.ids.addAll(favorites);
      }
      final mode = await _prefs.getString('${_prefix}theme');
      final savedLanguage = await _prefs.getString('${_prefix}language');
      if (['zh-Hans', 'zh-Hant', 'en'].contains(savedLanguage)) {
        language = savedLanguage!;
      }
      theme =
          ThemeMode.values.where((e) => e.name == mode).firstOrNull ??
          ThemeMode.system;
      final history = mortgageHttpEnabled
          ? null
          : await _prefs.getString(_historyKey);
      if (history != null) {
        for (final e in jsonDecode(history) as List) {
          conversations.add(
            Conversation(
              e['id'] as String,
              (e['messages'] as List)
                  .map((m) => m is String ? m : m['content'] as String)
                  .toList(),
              guestMessages: mortgageFixtureEnabled
                  ? const []
                  : (e['guestMessages'] as List? ?? e['messages'] as List)
                        .map(
                          (m) => m is String
                              ? GuestAgentMessage.user(m)
                              : GuestAgentMessage.fromHistoryJson(
                                  Map<String, dynamic>.from(m as Map),
                                ),
                        )
                        .toList(),
              fixtureTurns: mortgageFixtureEnabled
                  ? List<int>.from(e['fixtureTurns'] as List? ?? [])
                  : const [],
              fixtureSnapshots: mortgageFixtureEnabled
                  ? (e['fixtureSnapshots'] as List? ?? [])
                        .map((v) => fixtureCopy(v as Map))
                        .toList()
                  : const [],
            ),
          );
        }
      }
    } catch (_) {
      storageError = '本地记录读取失败，请检查设备存储。';
    }
    if (mortgageHttpEnabled) {
      try {
        await refreshRemoteHistory();
      } catch (_) {
        storageError = 'Remote conversation history unavailable.';
      }
    }
    notifyListeners();
  }

  int _historyGeneration = 0;
  Future<void> refreshRemoteHistory() async {
    if (!mortgageHttpEnabled) return;
    final request = ++_historyGeneration;
    conversations.clear();
    notifyListeners();
    final rows = await (mortgageFixture as AgentMortgageTransport)
        .conversations();
    if (_disposed || request != _historyGeneration) return;
    conversations
      ..clear()
      ..addAll(
        rows.map(
          (r) => Conversation(r['id'] as String, [
            r['title'] as String? ?? 'Conversation',
          ]),
        ),
      );
    notifyListeners();
  }

  Future<Conversation> remoteConversation(String conversationId) async {
    final rows = await (mortgageFixture as AgentMortgageTransport).messages(
      conversationId,
    );
    final texts = <String>[];
    final snapshots = <Map<String, dynamic>>[];
    final turns = <int>[];
    for (final row in rows) {
      if (row['role'] == 'user') {
        texts.add(row['content'] as String);
      } else {
        if (texts.isEmpty) texts.add('');
        final snapshot = row.containsKey('uiMessage')
            ? row
            : <String, dynamic>{
                'message': row,
                'uiMessage': {
                  'version': '1.0',
                  'id': row['id'],
                  'role': 'assistant',
                  'components': [],
                },
                'status': 'completed',
              };
        snapshots.add(fixtureCopy(snapshot));
        turns.add(texts.length - 1);
      }
    }
    return Conversation(
      conversationId,
      texts,
      fixtureSnapshots: snapshots,
      fixtureTurns: turns,
    );
  }

  void toggle(Property p) {
    if (favorites.contains(p.id)) {
      for (final folder in watchlists) {
        folder.ids.remove(p.id);
      }
      favorites.remove(p.id);
    } else {
      watchlists.first.ids.add(p.id);
      favorites.add(p.id);
    }
    persist();
  }

  void setTheme(ThemeMode mode) {
    theme = mode;
    persist();
  }

  void setLanguage(String value) {
    if (!['zh-Hans', 'zh-Hant', 'en'].contains(value)) {
      throw ArgumentError.value(value);
    }
    language = value;
    persist();
  }

  void saveConversation(
    String id,
    List<String> messages, {
    List<Map<String, dynamic>> fixtureSnapshots = const [],
    List<int> fixtureTurns = const [],
    List<GuestAgentMessage> guestMessages = const [],
  }) {
    if (mortgageHttpEnabled) return;
    conversations.removeWhere((c) => c.id == id);
    conversations.insert(
      0,
      Conversation(
        id,
        List.of(messages),
        guestMessages: mortgageFixtureEnabled
            ? const []
            : List.of(guestMessages),
        fixtureTurns: mortgageFixtureEnabled ? List.of(fixtureTurns) : const [],
        fixtureSnapshots: mortgageFixtureEnabled
            ? fixtureSnapshots.map(fixtureCopy).toList()
            : const [],
      ),
    );
    persist();
  }

  void persist() {
    final saved = favorites.toList();
    final folders = jsonEncode(
      watchlists
          .map(
            (folder) => {
              'id': folder.id,
              'name': folder.name,
              'ids': folder.ids.toList(),
            },
          )
          .toList(),
    );
    final mode = theme.name;
    final savedLanguage = language;
    final historyKey = _historyKey;
    final history = jsonEncode(
      conversations
          .map(
            (c) => {
              'id': c.id,
              'messages': c.messages,
              if (!mortgageFixtureEnabled && c.guestMessages.isNotEmpty)
                'guestMessages': c.guestMessages
                    .map((m) => m.toHistoryJson())
                    .toList(),
              if (mortgageFixtureEnabled)
                'fixtureSnapshots': c.fixtureSnapshots,
              if (mortgageFixtureEnabled) 'fixtureTurns': c.fixtureTurns,
            },
          )
          .toList(),
    );
    _writes = _writes.then((_) async {
      try {
        await _prefs.setStringList('${_prefix}favorites', saved);
        await _prefs.setString('${_prefix}watchlists', folders);
        await _prefs.setString('${_prefix}theme', mode);
        await _prefs.setString('${_prefix}language', savedLanguage);
        if (!mortgageHttpEnabled) await _prefs.setString(historyKey, history);
        storageError = null;
      } catch (_) {
        storageError = '本地保存失败；当前更改仅保留在本次会话。';
      }
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> flush() => _writes;
}

class Watchlist {
  Watchlist(this.id, this.name, this.ids);
  final String id, name;
  final Set<String> ids;
  Watchlist copy() => Watchlist(id, name, Set.of(ids));
}

String uniqueWatchlistName(String value, Iterable<String> existing) {
  final base = value.trim();
  final names = existing.map((name) => name.trim().toLowerCase()).toSet();
  var name = base, index = 1;
  while (names.contains(name.toLowerCase())) {
    name = '$base ($index)';
    index++;
  }
  return name;
}
