import '../../core/settings/app_settings.dart';
import '../../domain/models/cultivator.dart';

/// Persistence contract for cultivator state and local app settings.
/// Designed so M3+ can swap SharedPreferences for SQLite/Drift without
/// changing domain or UI layers.
abstract class CultivationRepository {
  Future<CultivatorState> loadCultivatorState();
  Future<void> saveCultivatorState(CultivatorState state);
  Future<void> clearCultivatorState();

  Future<AppSettings> loadSettings();
  Future<void> saveSettings(AppSettings settings);
}

/// Pure in-memory repository for deterministic unit and widget tests.
class InMemoryCultivationRepository implements CultivationRepository {
  InMemoryCultivationRepository({
    CultivatorState? initialState,
    AppSettings? initialSettings,
  })  : _state = initialState ?? CultivatorState.initial(),
        _settings = initialSettings ?? const AppSettings();

  CultivatorState _state;
  AppSettings _settings;

  @override
  Future<CultivatorState> loadCultivatorState() async => _state;

  @override
  Future<void> saveCultivatorState(CultivatorState state) async {
    _state = state;
  }

  @override
  Future<void> clearCultivatorState() async {
    _state = CultivatorState.initial();
  }

  @override
  Future<AppSettings> loadSettings() async => _settings;

  @override
  Future<void> saveSettings(AppSettings settings) async {
    _settings = settings;
  }
}
