/// An Electrum server address as configured.
///
/// Servers are stored with or without a scheme — Liquid entries usually omit
/// it and are always TLS — so anything that wants the host, the protocol, or
/// "is this an onion service" has to normalize first. That normalization used
/// to be copied into every caller; it lives here now.
///
/// Deliberately not self-validating: users type custom server URLs, and a
/// malformed one must still be displayable in the settings list. [uri] returns
/// null instead, so callers decide what an unusable address means to them.
final class ElectrumServerUrl {
  static const _defaultScheme = 'ssl';

  final String raw;

  const ElectrumServerUrl(this.raw);

  static bool isOnionHost(String host) =>
      host.endsWith('.onion') || host.endsWith('.onion.');

  String get _trimmed => raw.trim();

  bool get _hasScheme => _trimmed.contains('://');

  /// The configured scheme, or `ssl` when the address carries none.
  String get scheme =>
      _hasScheme ? _trimmed.split('://').first : _defaultScheme;

  /// Host and port without the scheme — what the user typed, and what the
  /// settings list shows.
  String get authority => _hasScheme ? _trimmed.split('://').last : _trimmed;

  /// Null when the address cannot be resolved to a host and port.
  Uri? get uri {
    final address = _trimmed;
    if (address.isEmpty) return null;

    final parsed = Uri.tryParse(
      _hasScheme ? address : '$_defaultScheme://$address',
    );
    if (parsed == null || parsed.host.isEmpty) return null;
    return parsed;
  }

  bool get isOnion {
    final host = uri?.host;
    return host != null && isOnionHost(host);
  }

  static final _scannedScheme = RegExp(
    r'^(ssl|tcp)://([a-zA-Z0-9.-]+):(\d+)$',
    caseSensitive: false,
  );
  static final _scannedSuffix = RegExp(
    r'^([a-zA-Z0-9.-]+):(\d+):([st])$',
    caseSensitive: false,
  );

  /// Parses an explicit Electrum server address from a QR code or pasted text.
  ///
  /// Accepts `ssl://host:port`, `tcp://host:port`, `host:port:s`, and
  /// `host:port:t`. Requires an explicit scheme or transport suffix so
  /// unrelated `word:number` strings are never misclassified as servers.
  static ({String cleanUrl, String host, int port, bool enableSsl})?
  tryParseScanned(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return null;

    if (_scannedScheme.firstMatch(trimmed) case final match?) {
      final scheme = match.group(1)?.toLowerCase();
      final host = match.group(2);
      final portText = match.group(3);
      final port = portText == null ? null : int.tryParse(portText);
      if (scheme == null ||
          host == null ||
          port == null ||
          port < 1 ||
          port > 65535 ||
          !_isValidScannedHost(host)) {
        return null;
      }
      return (
        cleanUrl: '$host:$port',
        host: host,
        port: port,
        enableSsl: scheme == 'ssl',
      );
    }

    if (_scannedSuffix.firstMatch(trimmed) case final match?) {
      final host = match.group(1);
      final portText = match.group(2);
      final suffix = match.group(3)?.toLowerCase();
      final port = portText == null ? null : int.tryParse(portText);
      if (host == null ||
          port == null ||
          suffix == null ||
          port < 1 ||
          port > 65535 ||
          !_isValidScannedHost(host)) {
        return null;
      }
      return (
        cleanUrl: '$host:$port',
        host: host,
        port: port,
        enableSsl: suffix == 's',
      );
    }

    return null;
  }

  static bool _isValidScannedHost(String host) =>
      host.contains('.') &&
      !host.startsWith('.') &&
      !host.endsWith('.') &&
      !host.contains('..');
}
