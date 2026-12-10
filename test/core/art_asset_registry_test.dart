import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiantu/core/assets/art_asset_manifest.dart';
import 'package:xiantu/core/assets/art_asset_registry.dart';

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
  group('ArtAssetRegistry & approval gate (M1.1)', () {
    final Uint8List validBytes = Uint8List.fromList(<int>[137, 80, 78, 71, 1, 2, 3, 4]);
    final String validSha = sha256.convert(validBytes).toString();
    final String wrongSha = '0' * 64;

    String buildManifestJson(List<Map<String, dynamic>> entries) {
      return jsonEncode(<String, dynamic>{
        'schema_version': 1,
        'assets': entries,
      });
    }

    test('approves only fully valid assets (status+file+license+sha256)', () async {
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
        ArtAssetRegistry.manifestBundlePath: Uint8List.fromList(utf8.encode(manifestJson)),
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

    test('draft preview works ONLY in non-release builds and never in release builds',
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
        ArtAssetRegistry.manifestBundlePath: Uint8List.fromList(utf8.encode(manifestJson)),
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

      // Release build MUST strictly refuse draft preview even if flag is true.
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
  });
}
