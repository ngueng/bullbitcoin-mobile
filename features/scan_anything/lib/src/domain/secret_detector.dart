/// Kind of secret material refused by Scan Anything.
enum DetectedSecretKind { recoveryPhrase, privateKey }

/// Detects recovery phrases and private keys before any other classifier runs.
///
/// Raw input is inspected in memory and never returned or logged.
abstract final class SecretDetector {
  static final _extendedPrivateKey = RegExp(
    r'(?<![A-Za-z0-9])(xprv|yprv|zprv|tprv|uprv|vprv)[1-9A-HJ-NP-Za-km-z]{80,}',
  );

  // Base58Check WIF private keys:
  // - Mainnet uncompressed: 51 chars starting with 5
  // - Mainnet compressed: 52 chars starting with K or L
  // - Testnet uncompressed: 51 chars starting with 9
  // - Testnet compressed: 52 chars starting with c
  static final _wifPrivateKey = RegExp(
    r'^(?:[59][1-9A-HJ-NP-Za-km-z]{50}|[KLc][1-9A-HJ-NP-Za-km-z]{51})$',
  );

  static final _bip39Word = RegExp(r'^[a-z]{3,8}$');
  static const _mnemonicLengths = {12, 15, 18, 21, 24};

  static DetectedSecretKind? detect(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    if (_extendedPrivateKey.hasMatch(trimmed)) {
      return DetectedSecretKind.privateKey;
    }

    if (_wifPrivateKey.hasMatch(trimmed)) {
      return DetectedSecretKind.privateKey;
    }

    // Check for BIP39-like word sequences (12/15/18/21/24 lowercase words,
    // optionally prefixed with numbering like "1. abandon 2. ability ...").
    final tokens = trimmed
        .split(RegExp(r'[\s,;]+'))
        .map((t) => t.replaceFirst(RegExp(r'^\d+[.)]\s*'), ''))
        .where((t) => t.isNotEmpty)
        .toList();

    if (_mnemonicLengths.contains(tokens.length) &&
        tokens.every((t) => _bip39Word.hasMatch(t.toLowerCase()))) {
      return DetectedSecretKind.recoveryPhrase;
    }

    return null;
  }
}
