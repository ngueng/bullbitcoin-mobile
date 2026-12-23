import 'package:primitives/primitives.dart';
import 'package:satoshifier/payment_request.dart';

import 'detect_bitcoin_string_usecase.dart';

/// A payment request recognized on any supported network.
final class DetectedPaymentRequest {
  final String raw;
  final PaymentRequest request;

  /// The network encoded by the request, or `null` for network-agnostic
  /// formats such as Lightning addresses and LNURLs.
  final Network? network;

  const DetectedPaymentRequest({
    required this.raw,
    required this.request,
    required this.network,
  });
}

/// Detects a payment request across mainnet, testnet, and regtest so callers
/// can distinguish matching-network requests from wrong-network ones.
final class DetectPaymentOnAnyNetworkUsecase {
  const DetectPaymentOnAnyNetworkUsecase();

  Future<DetectedPaymentRequest?> execute(
    String raw, {
    NetworkEnv? preferredEnvironment,
  }) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final environments = <NetworkEnv>[
      if (preferredEnvironment != null &&
          preferredEnvironment != NetworkEnv.signet)
        preferredEnvironment,
      for (final env in const [
        NetworkEnv.mainnet,
        NetworkEnv.testnet,
        NetworkEnv.regtest,
      ])
        if (env != preferredEnvironment) env,
    ];

    final detector = DetectBitcoinStringUsecase();
    for (final env in environments) {
      try {
        final request = await detector.execute(data: trimmed, environment: env);
        // PSBTs are handled separately as signed/unsigned transactions.
        if (request is PsbtPaymentRequest) return null;
        return DetectedPaymentRequest(
          raw: trimmed,
          request: request,
          network: _networkOf(request, trimmed),
        );
      } on Error {
        rethrow;
      } catch (_) {
        // Try the next network environment.
      }
    }
    return null;
  }

  static Network? _networkOf(PaymentRequest request, String raw) =>
      switch (request) {
        BitcoinPaymentRequest(:final isTestnet) =>
          isTestnet ? BitcoinNetwork.testnet : BitcoinNetwork.mainnet,
        LiquidPaymentRequest(:final isTestnet) =>
          isTestnet ? LiquidNetwork.testnet : LiquidNetwork.mainnet,
        Bip21PaymentRequest(:final network) => network,
        Bolt11PaymentRequest(:final isTestnet) =>
          raw.toLowerCase().contains('lnbcrt')
              ? BitcoinNetwork.regtest
              : isTestnet
              ? BitcoinNetwork.testnet
              : BitcoinNetwork.mainnet,
        LnAddressPaymentRequest() => null,
        PsbtPaymentRequest() => null,
      };
}
