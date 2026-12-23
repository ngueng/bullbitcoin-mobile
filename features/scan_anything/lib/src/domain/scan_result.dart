import 'package:primitives/primitives.dart';
import 'package:satoshifier/payment_request.dart';
import 'package:secrets/secrets.dart';
import 'package:wallet_import/wallet_import.dart';

import 'secret_detector.dart';

enum WrongNetworkKind { payment, ark, silentPayment, watchOnly }

/// Closed classification result produced by [ClassifyScanUsecase].
sealed class ScanResult {
  const ScanResult();
}

final class PaymentRequestScanResult extends ScanResult {
  final String raw;
  final PaymentRequest request;
  final Network? network;
  final bool canSwap;

  const PaymentRequestScanResult({
    required this.raw,
    required this.request,
    required this.network,
    required this.canSwap,
  });

  String get displayAddress => switch (request) {
    BitcoinPaymentRequest(:final address) => address,
    LiquidPaymentRequest(:final address) => address,
    Bip21PaymentRequest(:final address) => address,
    Bolt11PaymentRequest(:final invoice) => invoice,
    LnAddressPaymentRequest(:final address) => address,
    PsbtPaymentRequest(:final psbt) => psbt,
  };

  int? get amountSat => request.amountSat;

  bool get isExplorerAddress => switch (request) {
    BitcoinPaymentRequest() ||
    LiquidPaymentRequest() ||
    Bip21PaymentRequest() => network != null,
    Bolt11PaymentRequest() ||
    LnAddressPaymentRequest() ||
    PsbtPaymentRequest() => false,
  };
}

final class ArkAddressScanResult extends ScanResult {
  final String address;
  final BitcoinNetwork network;
  final bool arkEnabled;

  const ArkAddressScanResult({
    required this.address,
    required this.network,
    required this.arkEnabled,
  });
}

final class SilentPaymentScanResult extends ScanResult {
  final String address;
  final BitcoinNetwork network;
  final bool canPay;

  const SilentPaymentScanResult({
    required this.address,
    required this.network,
    required this.canPay,
  });
}

final class TransactionIdScanResult extends ScanResult {
  final String txid;
  final BitcoinNetwork network;

  const TransactionIdScanResult({required this.txid, required this.network});
}

final class SignedTransactionScanResult extends ScanResult {
  final String raw;
  final int byteLength;
  final bool isPsbt;

  const SignedTransactionScanResult({
    required this.raw,
    required this.byteLength,
    required this.isPsbt,
  });
}

final class ElectrumServerScanResult extends ScanResult {
  final String raw;
  final String cleanUrl;
  final String host;
  final int port;
  final bool enableSsl;

  const ElectrumServerScanResult({
    required this.raw,
    required this.cleanUrl,
    required this.host,
    required this.port,
    required this.enableSsl,
  });
}

final class WatchOnlyKeyScanResult extends ScanResult {
  final String raw;
  final WatchOnlyInput input;
  final String label;

  const WatchOnlyKeyScanResult({
    required this.raw,
    required this.input,
    required this.label,
  });
}

final class SignerExportScanResult extends ScanResult {
  final String raw;
  final WatchOnlyExport export;

  const SignerExportScanResult({required this.raw, required this.export});
}

final class OwnWalletKeyScanResult extends ScanResult {
  final WalletRegistration wallet;
  final String publicKey;

  const OwnWalletKeyScanResult({required this.wallet, required this.publicKey});
}

final class WrongNetworkScanResult extends ScanResult {
  final WrongNetworkKind kind;
  final Network scannedNetwork;
  final NetworkEnv activeEnvironment;
  final String displayValue;

  const WrongNetworkScanResult({
    required this.kind,
    required this.scannedNetwork,
    required this.activeEnvironment,
    required this.displayValue,
  });
}

/// Deliberately holds NO raw text: secrets are discarded at detection time.
final class SecretDetectedScanResult extends ScanResult {
  final DetectedSecretKind kind;

  const SecretDetectedScanResult({required this.kind});
}

final class UnknownTextScanResult extends ScanResult {
  final String raw;

  const UnknownTextScanResult({required this.raw});
}
