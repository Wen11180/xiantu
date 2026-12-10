import 'dart:io';

import 'package:xiantu/core/assets/asset_release_verifier.dart';

/// Automated asset manifest & structured `pubspec.yaml` verifier for Xiantu.
///
/// Usage:
///   dart run tool/verify_assets.dart             # Development CI check (allows pending/draft while enforcing schema & 12 required IDs/types)
///   dart run tool/verify_assets.dart --release   # Strict release gate (requires ALL 12 required assets to be approved, bundled, and SHA256-verified)
void main(List<String> args) {
  final bool strictRelease = args.contains('--release');
  final AssetGateVerificationResult result =
      AssetReleaseVerifier.verifyDirectory(
    Directory.current,
    strictRelease: strictRelease,
  );

  stdout.writeln('Xiantu Asset Manifest Verification Summary:');
  stdout.writeln('  Total entries   : ${result.totalEntries}');
  stdout.writeln('  Required M1 IDs : ${kRequiredM1AssetTypes.length}');
  stdout.writeln('  approved        : ${result.statusCounts['approved']}');
  stdout.writeln('  draft           : ${result.statusCounts['draft']}');
  stdout.writeln('  pending         : ${result.statusCounts['pending']}');
  stdout.writeln('  rejected        : ${result.statusCounts['rejected']}');
  stdout.writeln('  mode            : ${strictRelease ? 'RELEASE_GATE' : 'DEV_CI'}');
  stdout.writeln('  release_ready   : ${result.isReleaseReady}');

  if (!result.passed) {
    stderr.writeln('\nAsset verification FAILED (${result.errors.length} issue(s)):');
    for (final String e in result.errors) {
      stderr.writeln('  - $e');
    }
    exit(1);
  }

  if (!strictRelease && !result.isReleaseReady) {
    stdout.writeln(
      '\nDevelopment CI verification PASSED (NOTE: Formal release gate is NOT passed while assets remain pending/draft).',
    );
  } else {
    stdout.writeln('\nAsset verification PASSED.');
  }
}
