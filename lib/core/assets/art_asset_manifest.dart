import 'dart:convert';

import 'package:flutter/foundation.dart';

enum ArtAssetType {
  scene,
  character,
  overlay,
  video,
  audio,
  unknown,
}

enum ArtAssetStatus {
  pending,
  draft,
  approved,
  rejected,
}

enum AssetValidationIssue {
  emptyId,
  invalidPath,
  notApprovedStatus,
  rejectedAsset,
  missingLicense,
  missingOrInvalidSha256,
  fileNotBundled,
  sha256Mismatch,
}

@immutable
class AssetValidationReport {
  const AssetValidationReport({
    required this.entry,
    required this.fileExistsInBundle,
    required this.sha256Matches,
    required this.issues,
  });

  final ArtAssetEntry entry;
  final bool fileExistsInBundle;
  final bool sha256Matches;
  final List<AssetValidationIssue> issues;

  bool get isProductionReady => issues.isEmpty;

  /// Draft assets may only be previewed in non-release builds when the file
  /// actually exists in the asset bundle and status is explicitly `draft`.
  bool get isDraftPreviewEligible =>
      !kReleaseMode &&
      entry.status == ArtAssetStatus.draft &&
      entry.hasSafeRelativePath &&
      fileExistsInBundle;
}

@immutable
class ArtAssetEntry {
  const ArtAssetEntry({
    required this.id,
    required this.type,
    required this.path,
    required this.status,
    this.source,
    this.license,
    this.model,
    this.reference,
    this.prompt,
    this.sha256,
  });

  static final RegExp _sha256HexPattern = RegExp(r'^[a-fA-F0-9]{64}$');

  final String id;
  final ArtAssetType type;
  final String path;
  final ArtAssetStatus status;
  final String? source;
  final String? license;
  final String? model;
  final String? reference;
  final String? prompt;
  final String? sha256;

  bool get hasSafeRelativePath {
    final String trimmed = path.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('/') || trimmed.startsWith('\\')) return false;
    if (trimmed.contains('..')) return false;
    return true;
  }

  /// Full Flutter asset bundle path.
  String get bundlePath => path.startsWith('assets/') ? path : 'assets/$path';

  bool get hasValidLicense => license != null && license!.trim().isNotEmpty;

  bool get hasValidSha256Format =>
      sha256 != null && _sha256HexPattern.hasMatch(sha256!.trim());

  /// Metadata-level approval gate (file existence & digest verified by ArtAssetRegistry).
  bool get hasCompleteApprovalMetadata =>
      id.trim().isNotEmpty &&
      hasSafeRelativePath &&
      status == ArtAssetStatus.approved &&
      hasValidLicense &&
      hasValidSha256Format;

  factory ArtAssetEntry.fromJson(Map<String, dynamic> json) {
    return ArtAssetEntry(
      id: json['id'] as String? ?? '',
      type: _parseType(json['type'] as String?),
      path: json['path'] as String? ?? '',
      status: _parseStatus(json['status'] as String?),
      source: json['source'] as String?,
      license: json['license'] as String?,
      model: json['model'] as String?,
      reference: json['reference'] as String?,
      prompt: json['prompt'] as String?,
      sha256: json['sha256'] as String?,
    );
  }

  static ArtAssetType _parseType(String? raw) {
    switch (raw) {
      case 'scene':
        return ArtAssetType.scene;
      case 'character':
        return ArtAssetType.character;
      case 'overlay':
        return ArtAssetType.overlay;
      case 'video':
        return ArtAssetType.video;
      case 'audio':
        return ArtAssetType.audio;
      default:
        return ArtAssetType.unknown;
    }
  }

  static ArtAssetStatus _parseStatus(String? raw) {
    switch (raw) {
      case 'approved':
        return ArtAssetStatus.approved;
      case 'draft':
        return ArtAssetStatus.draft;
      case 'rejected':
        return ArtAssetStatus.rejected;
      case 'pending':
      default:
        return ArtAssetStatus.pending;
    }
  }
}

@immutable
class ArtAssetManifest {
  const ArtAssetManifest({
    required this.schemaVersion,
    required this.note,
    required this.assets,
  });

  factory ArtAssetManifest.empty() {
    return const ArtAssetManifest(
      schemaVersion: 1,
      note: 'Manifest not loaded.',
      assets: <ArtAssetEntry>[],
    );
  }

  factory ArtAssetManifest.fromJsonString(String jsonStr) {
    final Object? decoded = jsonDecode(jsonStr);
    if (decoded is! Map<String, dynamic>) {
      return ArtAssetManifest.empty();
    }
    final List<dynamic> rawAssets =
        (decoded['assets'] as List<dynamic>?) ?? const <dynamic>[];
    final List<ArtAssetEntry> entries = rawAssets
        .whereType<Map<String, dynamic>>()
        .map(ArtAssetEntry.fromJson)
        .toList();
    return ArtAssetManifest(
      schemaVersion: (decoded['schema_version'] as num?)?.toInt() ?? 1,
      note: decoded['note'] as String? ?? '',
      assets: entries,
    );
  }

  final int schemaVersion;
  final String note;
  final List<ArtAssetEntry> assets;
}
