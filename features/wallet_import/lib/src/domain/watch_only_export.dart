import 'dart:convert';

import 'package:primitives/primitives.dart';
import 'package:satoshifier/satoshifier.dart' show Descriptor;
import 'package:signers/signers.dart';

import 'watch_only_input.dart';

/// One watch-only account option parsed from a scanned key, descriptor, or
/// hardware signer export.
final class WatchOnlyExportAccount {
  final String label;
  final String? derivationPath;
  final WatchOnlyInput input;

  const WatchOnlyExportAccount({
    required this.label,
    required this.input,
    this.derivationPath,
  });
}

/// A parsed watch-only public key, descriptor, or multi-account signer export.
final class WatchOnlyExport {
  final String? deviceName;
  final String? masterFingerprint;
  final List<WatchOnlyExportAccount> accounts;
  final bool isSignerExport;

  WatchOnlyExport({
    required List<WatchOnlyExportAccount> accounts,
    this.deviceName,
    this.masterFingerprint,
    this.isSignerExport = false,
  }) : accounts = List.unmodifiable(accounts);

  /// Parses a single xpub/descriptor or a hardware signer JSON export
  /// (Coldcard, Passport, Keystone, SeedSigner). Returns `null` when [raw]
  /// is not a valid watch-only export or contains private key material.
  static Future<WatchOnlyExport?> tryParse(
    String raw, {
    NetworkEnv? environment,
  }) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('{') && trimmed.endsWith('}')) {
      final jsonExport = await _tryParseJsonExport(
        trimmed,
        environment: environment,
      );
      if (jsonExport != null) return jsonExport;
    }

    // Try direct descriptor or extended public key.
    final single = await WatchOnlyInput.parse(
      trimmed,
      environment: environment,
    );
    if (single case Ok(:final value)) {
      return WatchOnlyExport(
        accounts: [
          WatchOnlyExportAccount(
            label: _scriptLabel(value.scriptType),
            derivationPath: value.keyOrigin,
            input: value,
          ),
        ],
      );
    }

    // Some signers (e.g. Krux) emit multi-path descriptors; try normalizing
    // through Descriptor.parse to extract the external descriptor.
    try {
      final descriptor = Descriptor.parse(trimmed);
      final normalized = await WatchOnlyInput.parse(
        descriptor.external,
        environment: environment,
      );
      if (normalized case Ok(:final value)) {
        return WatchOnlyExport(
          accounts: [
            WatchOnlyExportAccount(
              label: _scriptLabel(value.scriptType),
              derivationPath: value.keyOrigin,
              input: value,
            ),
          ],
        );
      }
    } on Error {
      rethrow;
    } catch (_) {
      // Not a descriptor.
    }

    return null;
  }

  static Future<WatchOnlyExport?> _tryParseJsonExport(
    String raw, {
    NetworkEnv? environment,
  }) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;

    final xfp = switch (decoded['xfp']) {
      final String s when s.trim().isNotEmpty => s.trim().toUpperCase(),
      _ => null,
    };
    final deviceName = switch (decoded['device'] ?? decoded['chain']) {
      final String s when s.trim().isNotEmpty => s.trim(),
      _ => null,
    };

    final accounts = <WatchOnlyExportAccount>[];
    for (final entry in const [
      ('bip84', 'Native SegWit (BIP84)'),
      ('bip49', 'Nested SegWit (BIP49)'),
      ('bip44', 'Legacy (BIP44)'),
    ]) {
      final value = decoded[entry.$1];
      final String? candidate;
      String? derivationPath;
      if (value is String && value.trim().isNotEmpty) {
        candidate = value.trim();
      } else if (value is Map<String, dynamic>) {
        derivationPath = value['deriv'] is String
            ? (value['deriv'] as String).trim()
            : null;
        final pub = value['_pub'] ?? value['xpub'] ?? value['desc'];
        if (pub is String && pub.trim().isNotEmpty) {
          final cleanPub = pub.trim();
          if (xfp != null &&
              derivationPath != null &&
              !cleanPub.contains('(')) {
            final cleanPath = derivationPath.startsWith('m/')
                ? derivationPath.substring(2)
                : derivationPath;
            candidate = '[$xfp/$cleanPath]$cleanPub';
          } else {
            candidate = cleanPub;
          }
        } else {
          candidate = null;
        }
      } else {
        candidate = null;
      }

      if (candidate == null) continue;
      final parsed = await WatchOnlyInput.parse(
        candidate,
        environment: environment,
        signerDevice: SignerDevice.coldcardQ,
      );
      if (parsed case Ok(:final value)) {
        accounts.add(
          WatchOnlyExportAccount(
            label: entry.$2,
            derivationPath: derivationPath ?? value.keyOrigin,
            input: value,
          ),
        );
      }
    }

    if (accounts.isEmpty) return null;
    return WatchOnlyExport(
      deviceName: deviceName,
      masterFingerprint: xfp,
      accounts: accounts,
      isSignerExport: true,
    );
  }

  static String _scriptLabel(ScriptType scriptType) => switch (scriptType) {
    ScriptType.bip84 => 'Native SegWit (BIP84)',
    ScriptType.bip49 => 'Nested SegWit (BIP49)',
    ScriptType.bip44 => 'Legacy (BIP44)',
  };
}
