import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';
import 'package:xiantu/core/assets/asset_release_verifier.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this.files);

  final Map<String, Uint8List> files;

  @override
  Future<ByteData> load(String key) async {
    final Uint8List? bytes = files[key];
    if (bytes == null) {
      throw Exception('Asset not found: $key');
    }
    return ByteData.sublistView(bytes);
  }
}

void main() {
  group('ArtAssetRegistry & runtime approval gate (M1.1/M1.2)', () {
    final Uint8List validBytes =
        Uint8List.fromList(<int>[137, 80, 78, 71, 1, 2, 3, 4]);
    final String validSha = sha256.convert(validBytes).toString();
    final String wrongSha = '0' * 64;

    String buildManifestJson(List<Map<String, dynamic>> entries) {
      return jsonEncode(<String, dynamic>{
        'schema_version': 1,
        'assets': entries,
      });
    }

    test('approves only fully valid assets (status+file+license+sha256)',
        () async {
      final String manifestJson = buildManifestJson(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'valid_approved',
          'type': 'scene',
          'path': 'mortal/background.webp',
          'status': 'approved',
          'license': 'CC0 / Internal Commercial',
          'sha256': validSha,
        },
        <String, dynamic>{
          'id': 'approved_bad_sha',
          'type': 'scene',
          'path': 'qi/background.webp',
          'status': 'approved',
          'license': 'Internal Commercial',
          'sha256': wrongSha,
        },
        <String, dynamic>{
          'id': 'approved_missing_license',
          'type': 'character',
          'path': 'characters/male_mortal.png',
          'status': 'approved',
          'license': null,
          'sha256': validSha,
        },
        <String, dynamic>{
          'id': 'approved_missing_file',
          'type': 'character',
          'path': 'characters/missing.png',
          'status': 'approved',
          'license': 'Internal Commercial',
          'sha256': validSha,
        },
        <String, dynamic>{
          'id': 'pending_item',
          'type': 'overlay',
          'path': 'shared/mist.png',
          'status': 'pending',
        },
        <String, dynamic>{
          'id': 'rejected_item',
          'type': 'overlay',
          'path': 'mortal/foreground.png',
          'status': 'rejected',
          'license': 'Internal Commercial',
          'sha256': validSha,
        },
        <String, dynamic>{
          'id': 'unsafe_path_item',
          'type': 'scene',
          'path': '../secrets.png',
          'status': 'approved',
          'license': 'Internal Commercial',
          'sha256': validSha,
        },
      ]);

      final _FakeAssetBundle bundle = _FakeAssetBundle(<String, Uint8List>{
        ArtAssetRegistry.manifestBundlePath:
            Uint8List.fromList(utf8.encode(manifestJson)),
        'assets/mortal/background.webp': validBytes,
        'assets/qi/background.webp': validBytes,
        'assets/characters/male_mortal.png': validBytes,
        'assets/mortal/foreground.png': validBytes,
      });

      final ArtAssetRegistry registry = await ArtAssetRegistry.loadFromBundle(
        bundle: bundle,
        isReleaseBuild: false,
      );

      expect(registry.isProductionReady('valid_approved'), isTrue);
      expect(
        registry.resolve('valid_approved').mode,
        ResolvedAssetMode.approvedProduction,
      );

      expect(registry.isProductionReady('approved_bad_sha'), isFalse);
      expect(
        registry.reportFor('approved_bad_sha')!.issues,
        contains(AssetValidationIssue.sha256Mismatch),
      );

      expect(registry.isProductionReady('approved_missing_license'), isFalse);
      expect(
        registry.reportFor('approved_missing_license')!.issues,
        contains(AssetValidationIssue.missingLicense),
      );

      expect(registry.isProductionReady('approved_missing_file'), isFalse);
      expect(
        registry.reportFor('approved_missing_file')!.issues,
        contains(AssetValidationIssue.fileNotBundled),
      );

      expect(registry.isProductionReady('pending_item'), isFalse);
      expect(registry.isProductionReady('rejected_item'), isFalse);
      expect(
        registry.reportFor('rejected_item')!.issues,
        contains(AssetValidationIssue.rejectedAsset),
      );

      expect(registry.isProductionReady('unsafe_path_item'), isFalse);
      expect(
        registry.reportFor('unsafe_path_item')!.issues,
        contains(AssetValidationIssue.invalidPath),
      );
    });

    test(
        'draft preview works ONLY in non-release builds and never in release builds',
        () async {
      final String manifestJson = buildManifestJson(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'draft_scene',
          'type': 'scene',
          'path': 'mortal/draft_bg.webp',
          'status': 'draft',
          'license': 'WIP Internal',
          'sha256': validSha,
        },
      ]);

      final _FakeAssetBundle bundle = _FakeAssetBundle(<String, Uint8List>{
        ArtAssetRegistry.manifestBundlePath:
            Uint8List.fromList(utf8.encode(manifestJson)),
        'assets/mortal/draft_bg.webp': validBytes,
      });

      final ArtAssetRegistry devRegistry = await ArtAssetRegistry.loadFromBundle(
        bundle: bundle,
        isReleaseBuild: false,
      );
      expect(
        devRegistry.resolve('draft_scene', allowDevDraftPreview: false).mode,
        ResolvedAssetMode.placeholder,
      );
      expect(
        devRegistry.resolve('draft_scene', allowDevDraftPreview: true).mode,
        ResolvedAssetMode.devDraftPreview,
      );

      final ArtAssetRegistry releaseRegistry =
          await ArtAssetRegistry.loadFromBundle(
        bundle: bundle,
        isReleaseBuild: true,
      );
      expect(
        releaseRegistry.resolve('draft_scene', allowDevDraftPreview: true).mode,
        ResolvedAssetMode.placeholder,
      );
      expect(releaseRegistry.isProductionReady('draft_scene'), isFalse);
    });

    test(
        'draft preview strictly requires valid SHA-256 format AND matching file digest (CODEX-002-R2)',
        () async {
      final String manifestJson = buildManifestJson(<Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'draft_missing_sha',
          'type': 'scene',
          'path': 'mortal/draft_missing_sha.webp',
          'status': 'draft',
          'license': null,
        },
        <String, dynamic>{
          'id': 'draft_invalid_sha',
          'type': 'scene',
          'path': 'mortal/draft_invalid_sha.webp',
          'status': 'draft',
          'license': null,
          'sha256': 'not-a-valid-64-hex-sha256',
        },
        <String, dynamic>{
          'id': 'draft_wrong_sha',
          'type': 'scene',
          'path': 'mortal/draft_wrong_sha.webp',
          'status': 'draft',
          'license': null,
          'sha256': wrongSha,
        },
        <String, dynamic>{
          'id': 'draft_valid_sha',
          'type': 'scene',
          'path': 'mortal/draft_valid_sha.webp',
          'status': 'draft',
          'license': null,
          'sha256': validSha,
        },
      ]);

      final _FakeAssetBundle bundle = _FakeAssetBundle(<String, Uint8List>{
        ArtAssetRegistry.manifestBundlePath:
            Uint8List.fromList(utf8.encode(manifestJson)),
        'assets/mortal/draft_missing_sha.webp': validBytes,
        'assets/mortal/draft_invalid_sha.webp': validBytes,
        'assets/mortal/draft_wrong_sha.webp': validBytes,
        'assets/mortal/draft_valid_sha.webp': validBytes,
      });

      final ArtAssetRegistry devRegistry = await ArtAssetRegistry.loadFromBundle(
        bundle: bundle,
        isReleaseBuild: false,
      );

      // 1. Missing SHA-256 -> strictly blocked even in dev preview
      expect(
        devRegistry
            .resolve('draft_missing_sha', allowDevDraftPreview: true)
            .mode,
        ResolvedAssetMode.placeholder,
      );
      expect(
        devRegistry.reportFor('draft_missing_sha')!.issues,
        contains(AssetValidationIssue.missingOrInvalidSha256),
      );

      // 2. Invalid SHA-256 format -> strictly blocked even in dev preview
      expect(
        devRegistry
            .resolve('draft_invalid_sha', allowDevDraftPreview: true)
            .mode,
        ResolvedAssetMode.placeholder,
      );
      expect(
        devRegistry.reportFor('draft_invalid_sha')!.issues,
        contains(AssetValidationIssue.missingOrInvalidSha256),
      );

      // 3. Valid format but wrong digest -> strictly blocked even in dev preview
      expect(
        devRegistry
            .resolve('draft_wrong_sha', allowDevDraftPreview: true)
            .mode,
        ResolvedAssetMode.placeholder,
      );
      expect(
        devRegistry.reportFor('draft_wrong_sha')!.issues,
        contains(AssetValidationIssue.sha256Mismatch),
      );

      // 4. Valid format AND matching digest -> allowed ONLY when dev preview is enabled & non-release
      expect(
        devRegistry
            .resolve('draft_valid_sha', allowDevDraftPreview: false)
            .mode,
        ResolvedAssetMode.placeholder,
      );
      expect(
        devRegistry
            .resolve('draft_valid_sha', allowDevDraftPreview: true)
            .mode,
        ResolvedAssetMode.devDraftPreview,
      );
      expect(devRegistry.isProductionReady('draft_valid_sha'), isFalse);

      // Release build MUST block ALL draft assets regardless of valid SHA-256
      final ArtAssetRegistry releaseRegistry =
          await ArtAssetRegistry.loadFromBundle(
        bundle: bundle,
        isReleaseBuild: true,
      );
      for (final String id in <String>[
        'draft_missing_sha',
        'draft_invalid_sha',
        'draft_wrong_sha',
        'draft_valid_sha',
      ]) {
        expect(
          releaseRegistry.resolve(id, allowDevDraftPreview: true).mode,
          ResolvedAssetMode.placeholder,
        );
        expect(releaseRegistry.isProductionReady(id), isFalse);
      }
    });
  });

  group('AssetReleaseVerifier structured YAML & 12-asset release gate (M1.2)',
      () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('xiantu_asset_gate_');
    });

    tearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    const String basePubspec = '''
name: xiantu
flutter:
  assets:
    - assets/manifest.json
''';

    List<Map<String, dynamic>> buildAll12Pending() {
      return <Map<String, dynamic>>[
        <String, dynamic>{'id': 'mortal_scene', 'type': 'scene', 'path': 'mortal/background.webp', 'status': 'pending'},
        <String, dynamic>{'id': 'qi_scene', 'type': 'scene', 'path': 'qi/background.webp', 'status': 'pending'},
        <String, dynamic>{'id': 'male_mortal', 'type': 'character', 'path': 'characters/male_mortal.png', 'status': 'pending'},
        <String, dynamic>{'id': 'female_mortal', 'type': 'character', 'path': 'characters/female_mortal.png', 'status': 'pending'},
        <String, dynamic>{'id': 'male_qi', 'type': 'character', 'path': 'characters/male_qi.png', 'status': 'pending'},
        <String, dynamic>{'id': 'female_qi', 'type': 'character', 'path': 'characters/female_qi.png', 'status': 'pending'},
        <String, dynamic>{'id': 'meridian_base', 'type': 'character', 'path': 'practice/meridian.png', 'status': 'pending'},
        <String, dynamic>{'id': 'mist', 'type': 'overlay', 'path': 'shared/mist.png', 'status': 'pending'},
        <String, dynamic>{'id': 'mortal_foreground', 'type': 'overlay', 'path': 'mortal/foreground.png', 'status': 'pending'},
        <String, dynamic>{'id': 'qi_foreground', 'type': 'overlay', 'path': 'qi/foreground.png', 'status': 'pending'},
        <String, dynamic>{'id': 'breakthrough_qi', 'type': 'video', 'path': 'breakthrough/qi.mp4', 'status': 'pending'},
        <String, dynamic>{'id': 'ambient_audio', 'type': 'audio', 'path': 'shared/ambient.mp3', 'status': 'pending'},
      ];
    }

    test('empty manifest cannot bypass dev or release gate', () {
      final AssetGateVerificationResult res = AssetReleaseVerifier.verifyContents(
        manifestJson: jsonEncode(<String, dynamic>{'assets': <dynamic>[]}),
        pubspecYaml: basePubspec,
        projectRoot: tempDir,
        strictRelease: true,
      );
      expect(res.passed, isFalse);
      expect(res.isReleaseReady, isFalse);
      expect(
        res.errors.any((String e) => e.contains('empty')),
        isTrue,
      );
    });

    test('detects missing required ID, wrong type, and duplicate path', () {
      final List<Map<String, dynamic>> entries = buildAll12Pending();
      // 1. Delete required id `mortal_scene`
      entries.removeWhere((Map<String, dynamic> e) => e['id'] == 'mortal_scene');
      // 2. Corrupt type of `breakthrough_qi` from video -> scene
      entries.firstWhere((Map<String, dynamic> e) => e['id'] == 'breakthrough_qi')['type'] = 'scene';
      // 3. Duplicate path between `male_qi` and `female_qi`
      entries.firstWhere((Map<String, dynamic> e) => e['id'] == 'female_qi')['path'] = 'characters/male_qi.png';

      final AssetGateVerificationResult res = AssetReleaseVerifier.verifyContents(
        manifestJson: jsonEncode(<String, dynamic>{'assets': entries}),
        pubspecYaml: basePubspec,
        projectRoot: tempDir,
        strictRelease: false,
      );

      expect(res.passed, isFalse);
      expect(res.errors.any((String e) => e.contains('Missing required M1 asset id "mortal_scene"')), isTrue);
      expect(res.errors.any((String e) => e.contains('[breakthrough_qi] Type mismatch')), isTrue);
      expect(res.errors.any((String e) => e.contains('Duplicate asset path')), isTrue);
    });

    test('detects 0-byte invalid file, SHA256 mismatch, and structured YAML bundling', () {
      final List<Map<String, dynamic>> entries = buildAll12Pending();
      final File emptyFile = File('${tempDir.path}/assets/mortal/background.webp')
        ..createSync(recursive: true)
        ..writeAsBytesSync(<int>[]);
      expect(emptyFile.lengthSync(), 0);

      final List<int> realBytes = <int>[1, 2, 3, 4, 5];
      File('${tempDir.path}/assets/qi/background.webp')
        ..createSync(recursive: true)
        ..writeAsBytesSync(realBytes);

      entries.firstWhere((Map<String, dynamic> e) => e['id'] == 'mortal_scene')
        ..['status'] = 'approved'
        ..['license'] = 'Internal'
        ..['sha256'] = sha256.convert(<int>[]).toString();

      entries.firstWhere((Map<String, dynamic> e) => e['id'] == 'qi_scene')
        ..['status'] = 'approved'
        ..['license'] = 'Internal'
        ..['sha256'] = 'f' * 64; // Wrong hash

      const String pubspecWithMortalDir = '''
name: xiantu
flutter:
  assets:
    - assets/manifest.json
    - assets/mortal/
''';

      final AssetGateVerificationResult res = AssetReleaseVerifier.verifyContents(
        manifestJson: jsonEncode(<String, dynamic>{'assets': entries}),
        pubspecYaml: pubspecWithMortalDir,
        projectRoot: tempDir,
        strictRelease: false,
      );

      expect(res.passed, isFalse);
      // mortal_scene is covered by directory prefix `assets/mortal/`, so only empty-file error triggers:
      expect(res.errors.any((String e) => e.contains('empty (0 bytes)')), isTrue);
      expect(
        res.errors.any((String e) => e.contains('[mortal_scene]') && e.contains('pubspec.yaml')),
        isFalse,
      );
      // qi_scene fails both SHA256 mismatch and missing YAML registration:
      expect(res.errors.any((String e) => e.contains('[qi_scene] SHA256 mismatch')), isTrue);
      expect(
        res.errors.any((String e) => e.contains('[qi_scene]') && e.contains('pubspec.yaml')),
        isTrue,
      );
    });

    test('current project manifest passes DEV_CI (7 draft incl. 2 optional night + 7 pending) but strictly FAILS --release gate', () {
      final AssetGateVerificationResult devRes =
          AssetReleaseVerifier.verifyDirectory(
        Directory.current,
        strictRelease: false,
      );
      expect(devRes.passed, isTrue);
      expect(devRes.isReleaseReady, isFalse);
      expect(devRes.totalEntries, 14);
      expect(devRes.statusCounts['draft'], 7);
      expect(devRes.statusCounts['pending'], 7);
      expect(devRes.statusCounts['approved'], 0);

      final AssetGateVerificationResult releaseRes =
          AssetReleaseVerifier.verifyDirectory(
        Directory.current,
        strictRelease: true,
      );
      expect(releaseRes.passed, isFalse);
      expect(releaseRes.isReleaseReady, isFalse);
      expect(releaseRes.errors.length, 14);
    });
  });
}
