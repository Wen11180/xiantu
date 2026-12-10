import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/app_settings.dart';
import '../../domain/models/cultivator.dart';
import 'cultivation_repository.dart';

class SharedPrefsCultivationRepository implements CultivationRepository {
  SharedPrefsCultivationRepository(this._prefs);

  static const String stateStorageKey = 'xiantu.m1.cultivator_state.v1';
  static const String settingsStorageKey = 'xiantu.m1.app_settings.v1';

  final SharedPreferences _prefs;

  @override
  Future<CultivatorState> loadCultivatorState() async {
    final String? raw = _prefs.getString(stateStorageKey);
    if (raw == null || raw.isEmpty) {
      return CultivatorState.initial();
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return CultivatorState.fromJson(decoded);
      }
    } catch (_) {
      // Corrupt payload safely falls back to clean initial state.
    }
    return CultivatorState.initial();
  }

  @override
  Future<void> saveCultivatorState(CultivatorState state) async {
    await _prefs.setString(stateStorageKey, jsonEncode(state.toJson()));
  }

  @override
  Future<void> clearCultivatorState() async {
    await _prefs.remove(stateStorageKey);
  }

  @override
  Future<AppSettings> loadSettings() async {
    final String? raw = _prefs.getString(settingsStorageKey);
    if (raw == null || raw.isEmpty) {
      return const AppSettings();
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
    } catch (_) {
      // Safe fallback.
    }
    return const AppSettings();
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(settingsStorageKey, jsonEncode(settings.toJson()));
  }
}
