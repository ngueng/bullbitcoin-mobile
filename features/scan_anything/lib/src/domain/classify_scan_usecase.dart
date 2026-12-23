import 'dart:convert';

import 'package:address_view/payment_destination.dart';
import 'package:ark/ark.dart' show isArkAddress;
import 'package:electrum/electrum.dart' show ElectrumServerUrl;
import 'package:preferences/preferences.dart' show ActiveEnvironmentReader;
import 'package:primitives/primitives.dart';
import 'package:satoshifier/payment_request.dart';
import 'package:secrets/secrets.dart' show WalletInventory, WalletRegistration;
import 'package:silent/silent.dart' show Silent;
import 'package:wallet_import/wallet_import.dart' show WatchOnlyExport;

import 'scan_result.dart';
import 'secret_detector.dart';

typedef DetectPaymentFn = Future<DetectedPaymentRequest?> Function(
  String raw, {
  NetworkEnv? preferredEnvironment,
});

/// Classifies any QR, NFC, or pasted/entered text into a typed [ScanResult].
final class ClassifyScanUsecase {
  final ActiveEnvironmentReader Function() _environment;
  final WalletInventory Function() _inventory;
  final Silent? Function() _silent;
  final bool Function() _isArkEnabled;
  final Future<bool> Function(Network network) _canSwapTo;
  final DetectPaymentFn _detectPayment;

  const ClassifyScanUsecase({
    required this._environment,
    required this._inventory,
    required this._silent,
    required this._isArkEnabled,
    required this._canSwapTo,
    DetectPaymentFn? detectPayment,
  }) : _detectPayment = detectPayment ?? _defaultDetectPayment;

  static Future<DetectedPaymentRequest?> _defaultDetectPayment(
    String raw, {
    NetworkEnv? preferredEnvironment,
  }) => const PaymentDestinations().detectOnAnyNetwork(
    raw,
    preferredEnvironment: preferredEnvironment,
  );

  static final _hexTxid = RegExp(r'^[0-9a-fA-F]{64}$');
  static final _hexRawTx = RegExp(r'^[0-9a-fA-F]{120,}$');

  Future<ScanResult> execute(String raw) async {
    final trimmed = raw.trim();

    // 1. Refuse secrets FIRST and drop raw text immediately.
    final secretKind = SecretDetector.detect(trimmed);
    if (secretKind != null) {
      return SecretDetectedScanResult(kind: secretKind);
    }

    final activeEnv = await _readActiveEnvironment();
    final activeBitcoinNetwork = _bitcoinNetworkFor(activeEnv);

    // 2. Explicit Electrum server URI (ssl://, tcp://, host:port:s/t).
    final electrum = ElectrumServerUrl.tryParseScanned(trimmed);
    if (electrum != null) {
      return ElectrumServerScanResult(
        raw: trimmed,
        cleanUrl: electrum.cleanUrl,
        host: electrum.host,
        port: electrum.port,
        enableSsl: electrum.enableSsl,
      );
    }

    // 3. Ark address (ark1... / tark1...).
    final arkResult = _detectArkAddress(trimmed, activeEnv);
    if (arkResult != null) return arkResult;

    // 4. Silent Payment address (sp1... / tsp1...).
    final silentResult = await _detectSilentPaymentAddress(
      trimmed,
      activeEnv,
      activeBitcoinNetwork,
    );
    if (silentResult != null) return silentResult;

    // 5. Payment requests (Bitcoin, Liquid, BIP21, BOLT11, LNURL, LN Address).
    final payment = await _detectPayment(
      trimmed,
      preferredEnvironment: activeEnv,
    );
    if (payment != null) {
      final network = payment.network;
      if (network != null && network.env != activeEnv) {
        return WrongNetworkScanResult(
          kind: WrongNetworkKind.payment,
          scannedNetwork: network,
          activeEnvironment: activeEnv,
          displayValue: _displayAddressOf(payment.request),
        );
      }
      final canSwap =
          network != null &&
          payment.request is! Bolt11PaymentRequest &&
          payment.request is! LnAddressPaymentRequest &&
          await _canSwapTo(network);
      return PaymentRequestScanResult(
        raw: payment.raw,
        request: payment.request,
        network: network,
        canSwap: canSwap,
      );
    }

    // 6. PSBT (base64 cHNidP8...) or serialized raw signed Bitcoin transaction.
    final signedTx = _detectSignedTransaction(trimmed);
    if (signedTx != null) return signedTx;

    // 7. 64-character hex transaction ID.
    if (_hexTxid.hasMatch(trimmed)) {
      return TransactionIdScanResult(
        txid: trimmed.toLowerCase(),
        network: activeBitcoinNetwork,
      );
    }

    // 8. Watch-only key, descriptor, or multi-account hardware signer export.
    final export = await WatchOnlyExport.tryParse(trimmed);
    if (export != null && export.accounts.isNotEmpty) {
      final first = export.accounts.first.input;
      if (!export.isSignerExport || export.accounts.length == 1) {
        final existing = await _findExistingWallet(
          first.pubkey,
          network: first.network,
        );
        if (existing != null) {
          return OwnWalletKeyScanResult(
            wallet: existing,
            publicKey: first.pubkey,
          );
        }
      }
      if (first.network.env != activeEnv) {
        return WrongNetworkScanResult(
          kind: WrongNetworkKind.watchOnly,
          scannedNetwork: first.network,
          activeEnvironment: activeEnv,
          displayValue: first.pubkey,
        );
      }
      if (export.isSignerExport && export.accounts.length > 1) {
        return SignerExportScanResult(raw: trimmed, export: export);
      }
      return WatchOnlyKeyScanResult(
        raw: trimmed,
        input: first,
        label: export.accounts.first.label,
      );
    }

    // 9. Fallback: plain unrecognized text.
    return UnknownTextScanResult(raw: trimmed);
  }

  Future<NetworkEnv> _readActiveEnvironment() async {
    try {
      final result = await _environment().readActiveEnvironment();
      return switch (result) {
        Ok(:final value) => value.networkEnv,
        Err() => NetworkEnv.mainnet,
      };
    } on Exception {
      return NetworkEnv.mainnet;
    }
  }

  ScanResult? _detectArkAddress(String input, NetworkEnv activeEnv) {
    final lower = input.toLowerCase();
    if (!lower.startsWith('ark1') && !lower.startsWith('tark1')) return null;

    if (isArkAddress(input, network: BitcoinNetwork.mainnet)) {
      if (activeEnv != NetworkEnv.mainnet) {
        return WrongNetworkScanResult(
          kind: WrongNetworkKind.ark,
          scannedNetwork: BitcoinNetwork.mainnet,
          activeEnvironment: activeEnv,
          displayValue: input,
        );
      }
      return ArkAddressScanResult(
        address: input,
        network: BitcoinNetwork.mainnet,
        arkEnabled: _isArkEnabled(),
      );
    }

    if (isArkAddress(input, network: BitcoinNetwork.testnet)) {
      final targetNetwork = activeEnv == NetworkEnv.regtest
          ? BitcoinNetwork.regtest
          : BitcoinNetwork.testnet;
      if (activeEnv == NetworkEnv.mainnet) {
        return WrongNetworkScanResult(
          kind: WrongNetworkKind.ark,
          scannedNetwork: BitcoinNetwork.testnet,
          activeEnvironment: activeEnv,
          displayValue: input,
        );
      }
      return ArkAddressScanResult(
        address: input,
        network: targetNetwork,
        arkEnabled: _isArkEnabled(),
      );
    }

    return null;
  }

  Future<ScanResult?> _detectSilentPaymentAddress(
    String input,
    NetworkEnv activeEnv,
    BitcoinNetwork activeBitcoinNetwork,
  ) async {
    final lower = input.toLowerCase();
    if (!lower.startsWith('sp1') && !lower.startsWith('tsp1')) return null;

    final silent = _silent();
    final isMainnetPrefix = lower.startsWith('sp1');
    final candidateNetwork = isMainnetPrefix
        ? BitcoinNetwork.mainnet
        : activeEnv == NetworkEnv.regtest
        ? BitcoinNetwork.regtest
        : BitcoinNetwork.testnet;

    bool isValid = false;
    if (silent != null) {
      final validated = await silent.isSilentPaymentAddress(
        input,
        candidateNetwork,
      );
      if (validated case Ok(value: true)) isValid = true;
    }
    if (!isValid) return null;

    if (candidateNetwork.env != activeEnv) {
      return WrongNetworkScanResult(
        kind: WrongNetworkKind.silentPayment,
        scannedNetwork: candidateNetwork,
        activeEnvironment: activeEnv,
        displayValue: input,
      );
    }

    final canPay = switch (silent) {
      null => false,
      final s => switch (await s.isSetUp()) {
        Ok(value: true) => true,
        _ => false,
      },
    };
    return SilentPaymentScanResult(
      address: input,
      network: activeBitcoinNetwork,
      canPay: canPay,
    );
  }

  SignedTransactionScanResult? _detectSignedTransaction(String input) {
    if (input.startsWith('cHNidP8') || input.startsWith('cHN')) {
      try {
        final decoded = base64Decode(input);
        if (decoded.length >= 5 &&
            decoded[0] == 0x70 &&
            decoded[1] == 0x73 &&
            decoded[2] == 0x62 &&
            decoded[3] == 0x74 &&
            decoded[4] == 0xff) {
          return SignedTransactionScanResult(
            raw: input,
            byteLength: decoded.length,
            isPsbt: true,
          );
        }
      } on FormatException {
        return null;
      }
    }

    if (input.length.isEven && _hexRawTx.hasMatch(input)) {
      final prefix = input.substring(0, 8).toLowerCase();
      if (prefix == '01000000' || prefix == '02000000') {
        return SignedTransactionScanResult(
          raw: input.toLowerCase(),
          byteLength: input.length ~/ 2,
          isPsbt: false,
        );
      }
    }
    return null;
  }

  Future<WalletRegistration?> _findExistingWallet(
    String pubkey, {
    required BitcoinNetwork network,
  }) async {
    try {
      final matched = await _inventory().findWalletByPublicKey(
        pubkey,
        network: network,
      );
      return switch (matched) {
        Ok(:final value) => value,
        Err() => null,
      };
    } on Exception {
      return null;
    }
  }

  static BitcoinNetwork _bitcoinNetworkFor(NetworkEnv env) => switch (env) {
    NetworkEnv.mainnet => BitcoinNetwork.mainnet,
    NetworkEnv.testnet => BitcoinNetwork.testnet,
    NetworkEnv.signet => BitcoinNetwork.signet,
    NetworkEnv.regtest => BitcoinNetwork.regtest,
  };

  static String _displayAddressOf(PaymentRequest request) => switch (request) {
    BitcoinPaymentRequest(:final address) => address,
    LiquidPaymentRequest(:final address) => address,
    Bip21PaymentRequest(:final address) => address,
    Bolt11PaymentRequest(:final invoice) => invoice,
    LnAddressPaymentRequest(:final address) => address,
    PsbtPaymentRequest(:final psbt) => psbt,
  };
}
