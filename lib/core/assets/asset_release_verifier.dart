import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

/// Canonical M1 vertical slice required asset IDs and their exact allowed types.
/// Deleting entries or changing their type in `assets/manifest.json` MUST fail
/// both dev verification and the release gate.
const Map<String, String> kRequiredM1AssetTypes = <String, String>{
  'mortal_scene': 'scene',
  'qi_scene': 'scene',
  'male_mortal': 'character',
  'female_mortal': 'character',
  'male_qi': 'character',
  'female_qi': 'character',
  'meridian_base': 'character',
  'mist': 'overlay',
  'mortal_foreground': 'overlay',
  'qi_foreground': 'overlay',
  'breakthrough_qi': 'video',
  'ambient_audio': 'audio',
};

const Set<String> kValidAssetStatuses = <String>{
  'pending',
  'draft',
  'approved',
  'rejected',
};

const Map<String, Set<String>> kAllowedExtensionsByType = <String, Set<String>>{
  'scene': <String>{'.webp', '.png', '.jpg', '.jpeg'},
  'character': <String>{'.png', '.webp'},
  'overlay': <String>{'.png', '.webp'},
  'video': <String>{'.mp4'},
  'audio': <String>{'.mp3', '.m4a', '.ogg'},
};

class AssetGateVerificationResult {
  const AssetGateVerificationResult({
    required this.strictRelease,
    required this.totalEntries,
    required this.statusCounts,
    required this.errors,
  });

  final bool strictRelease;
  final int totalEntries;
  final Map<String, int> statusCounts;
  final List<String> errors;

  bool get passed => errors.isEmpty;

  /// True ONLY when every required M1 asset is approved and passes strict release checks.
  bool get isReleaseReady =>
      passed &&
      (statusCounts['approved'] ?? 0) >= kRequiredM1AssetTypes.length &&
      (statusCounts['pending'] ?? 0) == 0 &&
      (statusCounts['draft'] ?? 0) == 0 &&
      (statusCounts['rejected'] ?? 0) == 0;
}

/// Pure-Dart asset manifest & structured `pubspec.yaml` release gate verifier.
class AssetReleaseVerifier {
  static final RegExp _sha256Pattern = RegExp(r'^[a-fA-F0-9]{64}$');

  /// Verifies a project directory containing `assets/manifest.json` and `pubspec.yaml`.
  static AssetGateVerificationResult verifyDirectory(
    Directory projectRoot, {
    bool strictRelease = false,
  }) {
    final File manifestFile = File('${projectRoot.path}/assets/manifest.json');
    final File pubspecFile = File('${projectRoot.path}/pubspec.yaml');

    final List<String> errors = <String>[];
    final Map<String, int> statusCounts = <String, int>{
      'pending': 0,
      'draft': 0,
      'approved': 0,
      'rejected': 0,
    };

    if (!manifestFile.existsSync()) {
      errors.add('assets/manifest.json not found.');
    }
    if (!pubspecFile.existsSync()) {
      errors.add('pubspec.yaml not found.');
    }
    if (errors.isNotEmpty) {
      return AssetGateVerificationResult(
        strictRelease: strictRelease,
        totalEntries: 0,
        statusCounts: statusCounts,
        errors: errors,
      );
    }

    return verifyContents(
      manifestJson: manifestFile.readAsStringSync(),
      pubspecYaml: pubspecFile.readAsStringSync(),
      projectRoot: projectRoot,
      strictRelease: strictRelease,
    );
  }

  /// Verifies raw manifest JSON + pubspec YAML against files in [projectRoot].
  static AssetGateVerificationResult verifyContents({
    required String manifestJson,
    required String pubspecYaml,
    required Directory projectRoot,
    bool strictRelease = false,
  }) {
    final List<String> errors = <String>[];
    final Map<String, int> statusCounts = <String, int>{
      'pending': 0,
      'draft': 0,
      'approved': 0,
      'rejected': 0,
    };

    // 1. Structured YAML parsing for `flutter.assets`.
    final List<String> bundledAssets = _extractFlutterAssets(pubspecYaml, errors);
    if (!bundledAssets.contains('assets/manifest.json') &&
        !_isCoveredByFlutterAssets('assets/manifest.json', bundledAssets)) {
      errors.add('pubspec.yaml flutter.assets must register "assets/manifest.json".');
    }

    // 2. Parse manifest JSON.
    Object? decoded;
    try {
      decoded = jsonDecode(manifestJson);
    } catch (e) {
      errors.add('assets/manifest.json is not valid JSON: $e');
      return AssetGateVerificationResult(
        strictRelease: strictRelease,
        totalEntries: 0,
        statusCounts: statusCounts,
        errors: errors,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      errors.add('assets/manifest.json root must be a JSON object.');
      return AssetGateVerificationResult(
        strictRelease: strictRelease,
        totalEntries: 0,
        statusCounts: statusCounts,
        errors: errors,
      );
    }

    final Object? rawAssetsObj = decoded['assets'];
    if (rawAssetsObj is! List<dynamic> || rawAssetsObj.isEmpty) {
      errors.add(
        'Manifest "assets" array is empty or missing; empty manifests cannot bypass the asset gate.',
      );
      return AssetGateVerificationResult(
        strictRelease: strictRelease,
        totalEntries: 0,
        statusCounts: statusCounts,
        errors: errors,
      );
    }

    final Set<String> seenIds = <String>{};
    final Map<String, String> seenNormalizedPaths = <String, String>{};
    final Map<String, String> observedTypesById = <String, String>{};

    for (final Object? item in rawAssetsObj) {
      if (item is! Map<String, dynamic>) {
        errors.add('Manifest contains a non-object asset entry.');
        continue;
      }

      final String id = (item['id'] as String? ?? '').trim();
      final String type = (item['type'] as String? ?? '').trim();
      final String path = (item['path'] as String? ?? '').trim();
      final String status = (item['status'] as String? ?? '').trim();
      final String license = (item['license'] as String? ?? '').trim();
      final String sha = (item['sha256'] as String? ?? '').trim();

      if (id.isEmpty) {
        errors.add('Asset entry has empty id.');
        continue;
      }
      if (!seenIds.add(id)) {
        errors.add('[$id] Duplicate asset id in manifest.');
      }

      if (!kAllowedExtensionsByType.containsKey(type)) {
        errors.add('[$id] Invalid asset type "$type".');
      } else {
        observedTypesById[id] = type;
      }

      if (!kValidAssetStatuses.contains(status)) {
        errors.add('[$id] Invalid status "$status". Allowed: $kValidAssetStatuses');
        continue;
      }
      statusCounts[status] = (statusCounts[status] ?? 0) + 1;

      if (path.isEmpty ||
          path.startsWith('/') ||
          path.contains('..') ||
          path.contains('\\')) {
        errors.add('[$id] Invalid relative asset path: "$path"');
        continue;
      }

      final String bundlePath =
          path.startsWith('assets/') ? path : 'assets/$path';
      final String normalizedPath = bundlePath.toLowerCase();
      final String? existingOwner = seenNormalizedPaths[normalizedPath];
      if (existingOwner != null) {
        errors.add(
          '[$id] Duplicate asset path "$bundlePath" (already used by "$existingOwner").',
        );
      } else {
        seenNormalizedPaths[normalizedPath] = id;
      }

      // Extension check against asset type.
      final Set<String>? allowedExts = kAllowedExtensionsByType[type];
      if (allowedExts != null &&
          !allowedExts.any((String ext) => normalizedPath.endsWith(ext))) {
        errors.add(
          '[$id] File extension of "$bundlePath" does not match type "$type" (allowed: $allowedExts).',
        );
      }

      final File diskFile = File('${projectRoot.path}/$bundlePath');
      final bool isBundledInYaml =
          _isCoveredByFlutterAssets(bundlePath, bundledAssets);

      if (status == 'approved') {
        if (license.isEmpty) {
          errors.add('[$id] Approved asset is missing license metadata.');
        }
        if (!_sha256Pattern.hasMatch(sha)) {
          errors.add('[$id] Approved asset has missing or invalid sha256.');
        }
        if (!diskFile.existsSync()) {
          errors.add('[$id] Approved asset file missing on disk: $bundlePath');
        } else {
          final List<int> bytes = diskFile.readAsBytesSync();
          if (bytes.isEmpty) {
            errors.add('[$id] Approved asset file is empty (0 bytes): $bundlePath');
          } else if (_sha256Pattern.hasMatch(sha)) {
            final String actualSha = sha256.convert(bytes).toString();
            if (actualSha.toLowerCase() != sha.toLowerCase()) {
              errors.add(
                '[$id] SHA256 mismatch for $bundlePath '
                '(expected: $sha, actual: $actualSha)',
              );
            }
          }
        }
        if (!isBundledInYaml) {
          errors.add(
            '[$id] Approved asset "$bundlePath" is not registered in pubspec.yaml flutter.assets.',
          );
        }
      } else if (status == 'rejected') {
        if (isBundledInYaml) {
          errors.add(
            '[$id] Rejected asset "$bundlePath" must NOT be registered in pubspec.yaml.',
          );
        }
        if (strictRelease) {
          errors.add(
            '[$id] Release gate failed: status is "rejected" (must be "approved").',
          );
        }
      } else if (status == 'draft') {
        if (diskFile.existsSync()) {
          final List<int> bytes = diskFile.readAsBytesSync();
          if (bytes.isEmpty) {
            errors.add('[$id] Draft asset file on disk is empty (0 bytes): $bundlePath');
          } else if (sha.isNotEmpty) {
            if (!_sha256Pattern.hasMatch(sha)) {
              errors.add('[$id] Draft asset has invalid sha256 format.');
            } else {
              final String actualSha = sha256.convert(bytes).toString();
              if (actualSha.toLowerCase() != sha.toLowerCase()) {
                errors.add(
                  '[$id] Draft SHA256 mismatch for $bundlePath '
                  '(expected: $sha, actual: $actualSha)',
                );
              }
            }
          }
        }
        if (strictRelease) {
          errors.add(
            '[$id] Release gate failed: status is "draft" (must be "approved").',
          );
        }
      } else if (status == 'pending') {
        if (strictRelease) {
          errors.add(
            '[$id] Release gate failed: status is "pending" (must be "approved").',
          );
        }
      }
    }

    // 3. Enforce all 12 canonical required M1 asset IDs and exact types.
    for (final MapEntry<String, String> requiredEntry
        in kRequiredM1AssetTypes.entries) {
      final String reqId = requiredEntry.key;
      final String reqType = requiredEntry.value;
      if (!seenIds.contains(reqId)) {
        errors.add(
          'Missing required M1 asset id "$reqId" (expected type: "$reqType").',
        );
      } else if (observedTypesById[reqId] != reqType) {
        errors.add(
          '[$reqId] Type mismatch: expected "$reqType", got "${observedTypesById[reqId] ?? 'unknown'}".',
        );
      }
    }

    return AssetGateVerificationResult(
      strictRelease: strictRelease,
      totalEntries: rawAssetsObj.length,
      statusCounts: statusCounts,
      errors: errors,
    );
  }

  static List<String> _extractFlutterAssets(
    String pubspecYaml,
    List<String> errors,
  ) {
    try {
      final Object? doc = loadYaml(pubspecYaml);
      if (doc is! YamlMap) {
        errors.add('pubspec.yaml root must be a YAML map.');
        return const <String>[];
      }
      final Object? flutterSection = doc['flutter'];
      if (flutterSection is! YamlMap) {
        errors.add('pubspec.yaml is missing a "flutter" section.');
        return const <String>[];
      }
      final Object? assetsSection = flutterSection['assets'];
      if (assetsSection == null) {
        return const <String>[];
      }
      if (assetsSection is! YamlList) {
        errors.add('pubspec.yaml "flutter.assets" must be a YAML list.');
        return const <String>[];
      }
      final List<String> results = <String>[];
      for (final Object? entry in assetsSection) {
        if (entry is String && entry.trim().isNotEmpty) {
          results.add(entry.trim());
        } else if (entry is YamlMap && entry['path'] is String) {
          final String p = (entry['path'] as String).trim();
          if (p.isNotEmpty) results.add(p);
        }
      }
      return results;
    } catch (e) {
      errors.add('Failed to parse pubspec.yaml via structured YAML parser: $e');
      return const <String>[];
    }
  }

  static bool _isCoveredByFlutterAssets(
    String bundlePath,
    List<String> bundledAssets,
  ) {
    final String normalizedTarget = _normalizeAssetEntry(bundlePath);
    for (final String raw in bundledAssets) {
      final String entry = _normalizeAssetEntry(raw);
      if (entry == normalizedTarget) {
        return true;
      }
      // Flutter directory asset registration (e.g. `assets/mortal/` covers `assets/mortal/background.webp`,
      // matching direct children of that directory per Flutter asset bundling rules).
      if (entry.endsWith('/')) {
        if (normalizedTarget.startsWith(entry)) {
          final String remainder = normalizedTarget.substring(entry.length);
          if (remainder.isNotEmpty && !remainder.contains('/')) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static String _normalizeAssetEntry(String raw) {
    String s = raw.trim();
    while (s.startsWith('./')) {
      s = s.substring(2);
    }
    return s;
  }
}
