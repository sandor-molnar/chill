// Mentett sessionök tárolása (shared_preferences, JSON-listaként).
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'session.dart';

class SessionStore extends ChangeNotifier {
  SessionStore._();
  static final SessionStore instance = SessionStore._();

  static const _key = 'sessions.v1';
  static const _selectedKey = 'selected.v1';

  List<Session> sessions = [];
  String? selectedId;

  Session? get selected => sessions.where((s) => s.id == selectedId).firstOrNull ?? sessions.firstOrNull;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getStringList(_key);
    sessions = raw == null ? [...defaultSessions] : [for (final r in raw) Session.decode(r)];
    selectedId = p.getString(_selectedKey) ?? sessions.firstOrNull?.id;
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_key, [for (final s in sessions) s.encode()]);
    if (selectedId != null) await p.setString(_selectedKey, selectedId!);
  }

  Future<void> select(String id) async {
    selectedId = id;
    notifyListeners();
    await _save();
  }

  Future<void> upsert(Session s) async {
    final i = sessions.indexWhere((x) => x.id == s.id);
    if (i < 0) {
      sessions.add(s);
    } else {
      sessions[i] = s;
    }
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    sessions.removeWhere((s) => s.id == id);
    if (selectedId == id) selectedId = sessions.firstOrNull?.id;
    notifyListeners();
    await _save();
  }

  /// Lezárt képernyő oldalsó gombjai (A változat): előző / következő session.
  Session? neighbour(String id, int delta) {
    if (sessions.isEmpty) return null;
    final i = sessions.indexWhere((s) => s.id == id);
    return sessions[((i < 0 ? 0 : i) + delta) % sessions.length];
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
}
