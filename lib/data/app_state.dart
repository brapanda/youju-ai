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
  ThemeMode theme = ThemeMode.system;
  final Set<String> favorites = {};
  final List<Conversation> conversations = [];
  String? storageError;
  Future<void> _writes = Future.value();
  final _prefs = SharedPreferencesAsync();
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  String get _prefix => mock ? 'youju.dev.' : 'youju.';
  Future<void> restore() async {
    try {
      favorites.addAll(await _prefs.getStringList('${_prefix}favorites') ?? []);
      final mode = await _prefs.getString('${_prefix}theme');
      theme =
          ThemeMode.values.where((e) => e.name == mode).firstOrNull ??
          ThemeMode.system;
      final history = await _prefs.getString('${_prefix}history');
      if (history != null) {
        for (final e in jsonDecode(history) as List) {
          conversations.add(
            Conversation(
              e['id'] as String,
              List<String>.from(e['messages'] as List),
            ),
          );
        }
      }
    } catch (_) {
      storageError = '本地记录读取失败，请检查设备存储。';
    }
    notifyListeners();
  }

  void toggle(Property p) {
    favorites.contains(p.id) ? favorites.remove(p.id) : favorites.add(p.id);
    persist();
  }

  void setTheme(ThemeMode mode) {
    theme = mode;
    persist();
  }

  void saveConversation(String id, List<String> messages) {
    conversations.removeWhere((c) => c.id == id);
    conversations.insert(0, Conversation(id, List.of(messages)));
    persist();
  }

  void persist() {
    final saved = favorites.toList();
    final mode = theme.name;
    final history = jsonEncode(
      conversations.map((c) => {'id': c.id, 'messages': c.messages}).toList(),
    );
    _writes = _writes.then((_) async {
      try {
        await _prefs.setStringList('${_prefix}favorites', saved);
        await _prefs.setString('${_prefix}theme', mode);
        await _prefs.setString('${_prefix}history', history);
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
