import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const _relayLogKey = 'relay_log';
  static const _debugLinesKey = 'debug_lines';
  static const _maxDebugLines = 500;
  static const _maxRelayEntries = 200;

  static SharedPreferences? _prefs;

  /// Call once at app startup before anything else
  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // ── Relay log ──────────────────────────────────────────────────────────────

  static List<Map<String, String>> loadRelayLog() {
    final raw = _prefs?.getStringList(_relayLogKey) ?? [];
    return raw.map((e) {
      final decoded = jsonDecode(e) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    }).toList();
  }

  static Future<void> saveRelayLog(List<Map<String, String>> log) async {
    // Cap size so prefs don't grow forever
    final capped = log.take(_maxRelayEntries).toList();
    final encoded = capped.map((e) => jsonEncode(e)).toList();
    await _prefs?.setStringList(_relayLogKey, encoded);
  }

  static Future<void> clearRelayLog() async {
    await _prefs?.remove(_relayLogKey);
  }

  // ── Debug lines ────────────────────────────────────────────────────────────

  static List<String> loadDebugLines() {
    return _prefs?.getStringList(_debugLinesKey) ?? [];
  }

  static Future<void> saveDebugLines(List<String> lines) async {
    final capped = lines.take(_maxDebugLines).toList();
    await _prefs?.setStringList(_debugLinesKey, capped);
  }

  static Future<void> clearDebugLines() async {
    await _prefs?.remove(_debugLinesKey);
  }
}