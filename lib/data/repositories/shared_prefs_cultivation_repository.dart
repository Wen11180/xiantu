import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/app_settings.dart';
import '../../domain/models/cultivator.dart';
import '../../domain/models/practice_session.dart';
import 'cultivation_repository.dart';

/// Hardened SharedPreferences repository implementing M1.1 data reliability:
/// - Versioned envelope (v2) with SHA-256 payload integrity checksum
/// - Automatic v1 -> v2 schema migration
/// - Rolling backup slot written before overwriting primary
/// - Automatic backup restoration when primary is corrupted
/// - NEVER silently zeroes user cultivation when both primary and backup fail
/// - Active practice session persistence for abnormal exit recovery
class SharedPrefsCultivationRepository implements CultivationRepository {
  SharedPrefsCultivationRepository(this._prefs);

  static const String legacyStateKeyV1 = 'xiantu.m1.cultivator_state.v1';
  static const String primaryStateKeyV2 = 'xiantu.m1.cultivator_state.v2';
  static const String backupStateKeyV2 = 'xiantu.m1.cultivator_state.backup.v2';
  static const String practiceSessionKey = 'xiantu.m1.active_practice_session.v1';
  static const String settingsStorageKey = 'xiantu.m1.app_settings.v1';
  static const int currentEnvelopeVersion = 2;

  final SharedPreferences _prefs;

  @override
  Future<StateLoadResult> loadCultivatorState() async {
    final String? primaryRaw = _prefs.getString(primaryStateKeyV2);
    final String? backupRaw = _prefs.getString(backupStateKeyV2);
    final String? legacyRaw = _prefs.getString(legacyStateKeyV1);

    // 1. Fresh install: no v2, no backup, no v1.
    if ((primaryRaw == null || primaryRaw.isEmpty) &&
        (backupRaw == null || backupRaw.isEmpty) &&
        (legacyRaw == null || legacyRaw.isEmpty)) {
      return StateLoadResult(
        state: CultivatorState.initial(),
        status: StateLoadStatus.fresh,
      );
    }

    // 2. Try primary v2 envelope with SHA-256 verification.
    if (primaryRaw != null && primaryRaw.isNotEmpty) {
      final CultivatorState? parsedPrimary = _tryParseVerifiedEnvelope(primaryRaw);
      if (parsedPrimary != null) {
        return StateLoadResult(
          state: parsedPrimary,
          status: StateLoadStatus.loaded,
        );
      }
    }

    // 3. Primary missing or corrupt -> attempt automatic recovery from backup v2.
    if (backupRaw != null && backupRaw.isNotEmpty) {
      final CultivatorState? parsedBackup = _tryParseVerifiedEnvelope(backupRaw);
      if (parsedBackup != null) {
        // Heal primary from valid backup.
        await _writeEnvelope(primaryStateKeyV2, parsedBackup);
        return StateLoadResult(
          state: parsedBackup,
          status: StateLoadStatus.recoveredFromBackup,
          message: '主存档检测到异常，已自动从最近有效备份恢复您的修为与境界。',
        );
      }
    }

    // 4. Migrate from legacy v1 if present and valid.
    if (legacyRaw != null && legacyRaw.isNotEmpty) {
      final CultivatorState? migrated = _tryParseLegacyV1(legacyRaw);
      if (migrated != null) {
        await saveCultivatorState(migrated);
        await _prefs.remove(legacyStateKeyV1);
        return StateLoadResult(
          state: migrated,
          status: StateLoadStatus.migratedFromV1,
          message: '已自动将旧版存档迁移至带校验和保护的新版格式。',
        );
      }
    }

    // 5. Both primary & backup (and any legacy payload) are unreadable.
    //    CRITICAL RULE: NEVER silently zero or overwrite user cultivation!
    return StateLoadResult(
      state: CultivatorState.initial(),
      status: StateLoadStatus.corruptedRequiresAttention,
      message: '本地存档校验失败且备份不可用。为防止误清空修为，原始存档已原样保留，请勿覆盖或在确认后手动重置。',
      rawCorruptPayload: primaryRaw ?? backupRaw ?? legacyRaw,
    );
  }

  @override
  Future<void> saveCultivatorState(CultivatorState state) async {
    try {
      // Rotate existing valid primary into backup BEFORE overwriting primary.
      final String? existingPrimary = _prefs.getString(primaryStateKeyV2);
      if (existingPrimary != null &&
          existingPrimary.isNotEmpty &&
          _tryParseVerifiedEnvelope(existingPrimary) != null) {
        final bool backupOk =
            await _prefs.setString(backupStateKeyV2, existingPrimary);
        if (!backupOk) {
          throw const StorageSaveException('无法写入存档备份槽位');
        }
      }

      final bool primaryOk = await _writeEnvelope(primaryStateKeyV2, state);
      if (!primaryOk) {
        throw const StorageSaveException('本地存储拒绝写入主存档');
      }

      // Ensure backup exists even on the very first save.
      if (_prefs.getString(backupStateKeyV2) == null) {
        await _writeEnvelope(backupStateKeyV2, state);
      }
    } on StorageSaveException {
      rethrow;
    } catch (e) {
      throw StorageSaveException('保存修为存档时发生异常：$e', e);
    }
  }

  @override
  Future<void> clearCultivatorState() async {
    await _prefs.remove(primaryStateKeyV2);
    await _prefs.remove(backupStateKeyV2);
    await _prefs.remove(legacyStateKeyV1);
    await _prefs.remove(practiceSessionKey);
  }

  @override
  Future<ActivePracticeSession> loadPracticeSession() async {
    final String? raw = _prefs.getString(practiceSessionKey);
    if (raw == null || raw.isEmpty) {
      return const ActivePracticeSession.idle();
    }
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ActivePracticeSession.fromJson(decoded);
      }
    } catch (_) {
      // Malformed ephemeral session returns idle without touching cultivator state.
    }
    return const ActivePracticeSession.idle();
  }

  @override
  Future<void> savePracticeSession(ActivePracticeSession session) async {
    try {
      if (!session.isActive) {
        await _prefs.remove(practiceSessionKey);
        return;
      }
      final bool ok = await _prefs.setString(
        practiceSessionKey,
        jsonEncode(session.toJson()),
      );
      if (!ok) {
        throw const StorageSaveException('无法持久化当前主动修炼会话');
      }
    } on StorageSaveException {
      rethrow;
    } catch (e) {
      throw StorageSaveException('保存主动修炼会话失败：$e', e);
    }
  }

  @override
  Future<void> clearPracticeSession() async {
    await _prefs.remove(practiceSessionKey);
  }

  @override
  Future<bool> clearPracticeSessionIfMatches(
    String expectedSessionEventId,
  ) async {
    final ActivePracticeSession current = await loadPracticeSession();
    if (current.sessionEventId != expectedSessionEventId) {
      return false;
    }
    await _prefs.remove(practiceSessionKey);
    return true;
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
      // Safe fallback for UI preferences only.
    }
    return const AppSettings();
  }

  @override
  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(settingsStorageKey, jsonEncode(settings.toJson()));
  }

  Future<bool> _writeEnvelope(String key, CultivatorState state) {
    final Map<String, dynamic> payload = state.toJson();
    final String payloadJson = jsonEncode(payload);
    final String checksum = sha256.convert(utf8.encode(payloadJson)).toString();
    final Map<String, dynamic> envelope = <String, dynamic>{
      'envelopeVersion': currentEnvelopeVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'checksum': checksum,
      'payload': payload,
    };
    return _prefs.setString(key, jsonEncode(envelope));
  }

  CultivatorState? _tryParseVerifiedEnvelope(String raw) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final int? version = (decoded['envelopeVersion'] as num?)?.toInt();
      if (version != currentEnvelopeVersion) return null;

      final Object? payload = decoded['payload'];
      final String? storedChecksum = decoded['checksum'] as String?;
      if (payload is! Map<String, dynamic> || storedChecksum == null) {
        return null;
      }

      final String canonicalPayload = jsonEncode(payload);
      final String computedChecksum =
          sha256.convert(utf8.encode(canonicalPayload)).toString();
      if (computedChecksum != storedChecksum) {
        return null;
      }

      return CultivatorState.fromJson(payload);
    } catch (_) {
      return null;
    }
  }

  CultivatorState? _tryParseLegacyV1(String raw) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      if (!decoded.containsKey('cultivationScaled') &&
          !decoded.containsKey('realmId')) {
        return null;
      }
      return CultivatorState.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
