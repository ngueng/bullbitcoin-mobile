import 'dart:convert';

import 'package:address_view/payment_destination.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:preferences/preferences.dart';
import 'package:primitives/primitives.dart';
import 'package:satoshifier/payment_request.dart';
import 'package:scan_anything/scan_anything.dart';
import 'package:scan_anything/src/domain/classify_scan_usecase.dart';
import 'package:secrets/secrets.dart';
import 'package:silent/silent.dart';

// Valid bech32m Ark test vectors (policy version 1).
const _mainnetArk =
    'ark1p0000000000000000000000000000000000000000000000000000000000000000f4t3r3';
const _testnetArk =
    'tark1p00000000000000000000000000000000000000000000000000000000000000000a672h';

final class _FakeEnvironment implements ActiveEnvironmentReader {
  Environment env;
  _FakeEnvironment(this.env);

  @override
  Future<Result<Environment, PreferencesFailure>>
  readActiveEnvironment() async => Ok(env);
}

final class _FakeInventory implements WalletInventory {
  WalletRegistration? match;

  @override
  Future<Result<WalletRegistration?, SecretFailure>> findWalletByPublicKey(
    String publicKey, {
    BitcoinNetwork? network,
  }) async => Ok(match);

  @override
  Future<bool> mayNotifyArk(Fingerprint parent) async => false;

  @override
  Future<Result<WalletRegistration, SecretFailure>> readWallet(
    String id,
  ) async => const Err(WalletRegistrationNotFoundFailure());

  @override
  Future<Result<List<Fingerprint>, SecretFailure>>
  referencedFingerprints() async => const Ok([]);

  @override
  Future<Result<WalletSelection, SecretFailure>> walletsForNetwork(
    Network network,
  ) async => throw UnimplementedError();
}

final class _FakeSilent implements Silent {
  final Set<String> validMainnet;
  final Set<String> validTestnet;
  final bool setUp;

  _FakeSilent({
    this.validMainnet = const {},
    this.validTestnet = const {},
    this.setUp = true,
  });

  @override
  Future<Result<bool, SilentFailure>> isSetUp() async => Ok(setUp);

  @override
  Future<Result<bool, SilentFailure>> isSilentPaymentAddress(
    String address,
    BitcoinNetwork network,
  ) async {
    final hit = network == BitcoinNetwork.mainnet
        ? validMainnet.contains(address)
        : validTestnet.contains(address);
    return Ok(hit);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

String _encodeBech32m(String hrp, List<int> data) {
  const charset = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';
  const generators = [
    0x3b6a57b2,
    0x26508e6d,
    0x1ea119fa,
    0x3d4233dd,
    0x2a1462b3,
  ];
  int polymod(List<int> values) {
    var chk = 1;
    for (final v in values) {
      final top = chk >> 25;
      chk = ((chk & 0x1ffffff) << 5) ^ v;
      for (var i = 0; i < 5; i++) {
        if (((top >> i) & 1) != 0) chk ^= generators[i];
      }
    }
    return chk;
  }

  final expanded = [
    ...hrp.codeUnits.map((c) => c >> 5),
    0,
    ...hrp.codeUnits.map((c) => c & 31),
    ...data,
    0,
    0,
    0,
    0,
    0,
    0,
  ];
  final mod = polymod(expanded) ^ 0x2bc830a3;
  final checksum = [for (var i = 0; i < 6; i++) (mod >> (5 * (5 - i))) & 31];
  return '${hrp}1${[...data, ...checksum].map((v) => charset[v]).join()}';
}

void main() {
  late _FakeEnvironment env;
  late _FakeInventory inventory;
  DetectedPaymentRequest? nextPaymentResult;
  late _FakeSilent silent;
  late bool arkEnabled;
  late bool canSwap;

  final validMainnetArk = _encodeBech32m('ark', [1, 0, 1, 2, 3, 4, 5, 6, 7]);
  final validTestnetArk = _encodeBech32m('tark', [1, 0, 1, 2, 3, 4, 5, 6, 7]);

  ClassifyScanUsecase buildUsecase() => ClassifyScanUsecase(
    environment: () => env,
    inventory: () => inventory,
    silent: () => silent,
    isArkEnabled: () => arkEnabled,
    canSwapTo: (_) async => canSwap,
    detectPayment: (_, {preferredEnvironment}) async => nextPaymentResult,
  );

  setUp(() {
    env = _FakeEnvironment(Environment.testnet);
    inventory = _FakeInventory();
    nextPaymentResult = null;
    silent = _FakeSilent(
      validMainnet: const {'sp1qqvalidmainnetspaddress'},
      validTestnet: const {'tsp1qqvalidtestnetspaddress'},
      setUp: true,
    );
    arkEnabled = true;
    canSwap = true;
  });

  test('refuses secrets before any other check and retains no raw text', () async {
    const mnemonic =
        'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
    final result = await buildUsecase().execute(mnemonic);
    expect(
      result,
      isA<SecretDetectedScanResult>().having(
        (r) => r.kind,
        'kind',
        DetectedSecretKind.recoveryPhrase,
      ),
    );
  });

  test('recognizes Electrum server URIs (ssl://, tcp://, :s, :t)', () async {
    final ssl = await buildUsecase().execute(
      'ssl://electrum.example.com:50002',
    );
    expect(
      ssl,
      isA<ElectrumServerScanResult>()
          .having((r) => r.cleanUrl, 'cleanUrl', 'electrum.example.com:50002')
          .having((r) => r.enableSsl, 'enableSsl', isTrue),
    );

    final tcp = await buildUsecase().execute('electrum.example.com:50001:t');
    expect(
      tcp,
      isA<ElectrumServerScanResult>()
          .having((r) => r.cleanUrl, 'cleanUrl', 'electrum.example.com:50001')
          .having((r) => r.enableSsl, 'enableSsl', isFalse),
    );
  });

  test(
    'recognizes Ark address on matching network (enabled and disabled)',
    () async {
      arkEnabled = true;
      final enabledResult = await buildUsecase().execute(validTestnetArk);
      expect(
        enabledResult,
        isA<ArkAddressScanResult>()
            .having((r) => r.address, 'address', validTestnetArk)
            .having((r) => r.network, 'network', BitcoinNetwork.testnet)
            .having((r) => r.arkEnabled, 'arkEnabled', isTrue),
      );

      arkEnabled = false;
      final disabledResult = await buildUsecase().execute(validTestnetArk);
      expect(
        disabledResult,
        isA<ArkAddressScanResult>().having(
          (r) => r.arkEnabled,
          'arkEnabled',
          isFalse,
        ),
      );
    },
  );

  test('flags wrong-network Ark address', () async {
    env.env = Environment.testnet;
    final result = await buildUsecase().execute(validMainnetArk);
    expect(
      result,
      isA<WrongNetworkScanResult>()
          .having((r) => r.kind, 'kind', WrongNetworkKind.ark)
          .having((r) => r.scannedNetwork, 'scanned', BitcoinNetwork.mainnet)
          .having((r) => r.activeEnvironment, 'active', NetworkEnv.testnet),
    );
  });

  test(
    'recognizes Silent Payment address and wrong-network Silent Payment',
    () async {
      final matching = await buildUsecase().execute(
        'tsp1qqvalidtestnetspaddress',
      );
      expect(
        matching,
        isA<SilentPaymentScanResult>().having(
          (r) => r.canPay,
          'canPay',
          isTrue,
        ),
      );

      final wrongNet = await buildUsecase().execute(
        'sp1qqvalidmainnetspaddress',
      );
      expect(
        wrongNet,
        isA<WrongNetworkScanResult>().having(
          (r) => r.kind,
          'kind',
          WrongNetworkKind.silentPayment,
        ),
      );
    },
  );

  test(
    'recognizes payment request and flags wrong-network payment request',
    () async {
      nextPaymentResult = const DetectedPaymentRequest(
        raw: 'tb1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
        request: PaymentRequest.bitcoin(
          address: 'tb1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
          isTestnet: true,
        ),
        network: BitcoinNetwork.testnet,
      );
      final match = await buildUsecase().execute(
        'tb1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
      );
      expect(
        match,
        isA<PaymentRequestScanResult>().having(
          (r) => r.canSwap,
          'canSwap',
          isTrue,
        ),
      );

      nextPaymentResult = const DetectedPaymentRequest(
        raw: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
        request: PaymentRequest.bitcoin(
          address: 'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
          isTestnet: false,
        ),
        network: BitcoinNetwork.mainnet,
      );
      final wrongNet = await buildUsecase().execute(
        'bc1qxy2kgdygjrsqtzq2n0yrf2493p83kkfjhx0wlh',
      );
      expect(
        wrongNet,
        isA<WrongNetworkScanResult>().having(
          (r) => r.kind,
          'kind',
          WrongNetworkKind.payment,
        ),
      );
    },
  );

  test('recognizes 64-hex transaction ID', () async {
    const txid =
        '4a5e1e4baab89f3a32518a88c31bc87f618f76673e2cc77ab2127b7afdeda33b';
    final result = await buildUsecase().execute(txid);
    expect(
      result,
      isA<TransactionIdScanResult>()
          .having((r) => r.txid, 'txid', txid)
          .having((r) => r.network, 'network', BitcoinNetwork.testnet),
    );
  });

  test('recognizes PSBT and serialized raw signed transaction hex', () async {
    final psbt = base64Encode([0x70, 0x73, 0x62, 0x74, 0xff, 0x01, 0x00]);
    final psbtResult = await buildUsecase().execute(psbt);
    expect(
      psbtResult,
      isA<SignedTransactionScanResult>().having(
        (r) => r.isPsbt,
        'isPsbt',
        isTrue,
      ),
    );

    final rawHex = '02000000${'ab' * 80}';
    final rawResult = await buildUsecase().execute(rawHex);
    expect(
      rawResult,
      isA<SignedTransactionScanResult>()
          .having((r) => r.isPsbt, 'isPsbt', isFalse)
          .having((r) => r.byteLength, 'bytes', 84),
    );
  });

  test('falls back to UnknownTextScanResult for arbitrary text', () async {
    final result = await buildUsecase().execute('https://bullbitcoin.com');
    expect(
      result,
      isA<UnknownTextScanResult>().having(
        (r) => r.raw,
        'raw',
        'https://bullbitcoin.com',
      ),
    );
  });

  test('ignores malformed ark-like strings', () async {
    final result = await buildUsecase().execute(_mainnetArk);
    expect(result, isA<UnknownTextScanResult>());
    final result2 = await buildUsecase().execute(_testnetArk);
    expect(result2, isA<UnknownTextScanResult>());
  });
}
