import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Automated asset manifest & Flutter pubspec.yaml verifier for Xiantu.
///
/// Usage:
///   dart run tool/verify_assets.dart             # Standard CI verification
///   dart run tool/verify_assets.dart --release   # Strict release gate (fails if any asset is not approved)
void main(List<String> args) {
  final bool strictRelease = args.contains('--release');
  final File manifestFile = File('assets/manifest.json');
  final File pubspecFile = File('pubspec.yaml');

  if (!manifestFile.existsSync()) {
    stderr.writeln('ERROR: assets/manifest.json not found.');
    exit(1);
  }
  if (!pubspecFile.existsSync()) {
    stderr.writeln('ERROR: pubspec.yaml not found.');
    exit(1);
  }

  final Object? decoded = jsonDecode(manifestFile.readAsStringSync());
  if (decoded is! Map<String, dynamic>) {
    stderr.writeln('ERROR: assets/manifest.json root must be a JSON object.');
    exit(1);
  }

  final List<dynamic> rawAssets =
      (decoded['assets'] as List<dynamic>?) ?? const <dynamic>[];
  final String pubspecText = pubspecFile.readAsStringSync();

  const Set<String> validStatuses = <String>{
    'pending',
    'draft',
    'approved',
    'rejected',
  };
  final RegExp sha256Pattern = RegExp(r'^[a-fA-F0-9]{64}$');

  final Set<String> seenIds = <String>{};
  final List<String> errors = <String>[];
  final Map<String, int> statusCounts = <String, int>{
    'pending': 0,
    'draft': 0,
    'approved': 0,
    'rejected': 0,
  };

  for (final Object? item in rawAssets) {
    if (item is! Map<String, dynamic>) {
      errors.add('Manifest contains a non-object asset entry.');
      continue;
    }

    final String id = (item['id'] as String? ?? '').trim();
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
    if (!validStatuses.contains(status)) {
      errors.add('[$id] Invalid status "$status". Allowed: $validStatuses');
      continue;
    }
    statusCounts[status] = (statusCounts[status] ?? 0) + 1;

    if (path.isEmpty || path.startsWith('/') || path.contains('..')) {
      errors.add('[$id] Invalid relative asset path: "$path"');
      continue;
    }

    final String bundlePath = path.startsWith('assets/') ? path : 'assets/$path';
    final File diskFile = File(bundlePath);

    if (status == 'approved') {
      if (license.isEmpty) {
        errors.add('[$id] Approved asset is missing license metadata.');
      }
      if (!sha256Pattern.hasMatch(sha)) {
        errors.add('[$id] Approved asset has missing or invalid sha256.');
      }
      if (!diskFile.existsSync()) {
        errors.add('[$id] Approved asset file missing on disk: $bundlePath');
      } else if (sha256Pattern.hasMatch(sha)) {
        final String actualSha =
            sha256.convert(diskFile.readAsBytesSync()).toString();
        if (actualSha.toLowerCase() != sha.toLowerCase()) {
          errors.add(
            '[$id] SHA256 mismatch for $bundlePath '
            '(expected: $sha, actual: $actualSha)',
          );
        }
      }
      if (!pubspecText.contains(bundlePath)) {
        errors.add(
          '[$id] Approved asset "$bundlePath" is not registered in pubspec.yaml.',
        );
      }
    } else if (status == 'draft' || status == 'rejected') {
      // Never allow rejected assets to be bundled in pubspec.yaml.
      if (status == 'rejected' && pubspecText.contains(bundlePath)) {
        errors.add(
          '[$id] Rejected asset "$bundlePath" must NOT be listed in pubspec.yaml.',
        );
      }
      if (strictRelease) {
        errors.add(
          '[$id] Release gate failed: status is "$status" (must be "approved").',
        );
      }
    } else if (status == 'pending' && strictRelease) {
      errors.add(
        '[$id] Release gate failed: status is "pending" (must be "approved").',
      );
    }
  }

  stdout.writeln('Xiantu Asset Manifest Verification Summary:');
  stdout.writeln('  Total entries : ${rawAssets.length}');
  stdout.writeln('  approved      : ${statusCounts['approved']}');
  stdout.writeln('  draft         : ${statusCounts['draft']}');
  stdout.writeln('  pending       : ${statusCounts['pending']}');
  stdout.writeln('  rejected      : ${statusCounts['rejected']}');
  stdout.writeln('  mode          : ${strictRelease ? 'RELEASE_GATE' : 'DEV_CI'}');

  if (errors.isNotEmpty) {
    stderr.writeln('\nAsset verification FAILED (${errors.length} issue(s)):');
    for (final String e in errors) {
      stderr.writeln('  - $e');
    }
    exit(1);
  }

  stdout.writeln('\nAsset verification PASSED.');
}
