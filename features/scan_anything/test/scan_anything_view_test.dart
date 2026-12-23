import 'package:bull_ui/app_theme.dart';
import 'package:bull_ui/bull_ui.dart' show bullUiLocalizationsDelegate;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mempool/mempool.dart';
import 'package:preferences/preferences.dart';
import 'package:primitives/primitives.dart';
import 'package:scan_anything/scan_anything.dart';
import 'package:scan_anything/src/domain/classify_scan_usecase.dart';
import 'package:scan_anything/src/domain/open_scan_explorer_usecase.dart';
import 'package:scan_anything/src/presentation/scan_anything_cubit.dart';
import 'package:scan_anything/src/views/scan_anything_view.dart';
import 'package:scanning/scanning.dart' show ScanningCapabilities;
import 'package:secrets/secrets.dart';

final class _Env implements ActiveEnvironmentReader {
  final Environment value;
  const _Env(this.value);

  @override
  Future<Result<Environment, PreferencesFailure>>
  readActiveEnvironment() async => Ok(value);
}

final class _Inventory implements WalletInventory {
  @override
  Future<Result<WalletRegistration?, SecretFailure>> findWalletByPublicKey(
    String publicKey, {
    BitcoinNetwork? network,
  }) async => const Ok(null);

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

final class _NoopMempoolLinks implements MempoolLinks {
  @override
  Future<Result<Uri, MempoolFailure>> address(
    String address, {
    required Network network,
  }) async => Ok(Uri.parse('https://mempool.space/address/$address'));

  @override
  Future<Result<Uri, MempoolFailure>> transaction(
    String txid, {
    required Network network,
    String? fragment,
  }) async => Ok(Uri.parse('https://mempool.space/tx/$txid'));

  @override
  Future<Result<Uri, MempoolFailure>> unblindedTransaction(
    String path, {
    required LiquidNetwork network,
  }) async => Ok(Uri.parse('https://liquid.network/$path'));
}

String _bech32m(String hrp, List<int> data) {
  const charset = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';
  const generators = [
    0x3b6a57b2,
    0x26508e6d,
    0x1ea119fa,
    0x3d4233dd,
    0x2a1462b3,
  ];
  var chk = 1;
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
  for (final v in expanded) {
    final top = chk >> 25;
    chk = ((chk & 0x1ffffff) << 5) ^ v;
    for (var i = 0; i < 5; i++) {
      if (((top >> i) & 1) != 0) chk ^= generators[i];
    }
  }
  final mod = chk ^ 0x2bc830a3;
  final checksum = [for (var i = 0; i < 6; i++) (mod >> (5 * (5 - i))) & 31];
  return '${hrp}1${[...data, ...checksum].map((v) => charset[v]).join()}';
}

void main() {
  Widget buildHarness({
    required bool arkEnabled,
    void Function(String)? onSend,
  }) {
    final classify = ClassifyScanUsecase(
      environment: () => const _Env(Environment.testnet),
      inventory: () => _Inventory(),
      silent: () => null,
      isArkEnabled: () => arkEnabled,
      canSwapTo: (_) async => false,
      detectPayment: (_, {preferredEnvironment}) async => null,
    );
    final explorer = OpenScanExplorerUsecase(links: () => _NoopMempoolLinks());
    final actions = ScanActionHandlers(
      openSend: (_, raw) async => onSend?.call(raw),
      openSilentSend: (_, _) async {},
      openSwap: (_, {required address, required network}) async {},
      openSignedTransaction: (_, _) async {},
      openWatchOnlyImport: (_, _) async {},
      openAddElectrumServer: (_, {required url, required enableSsl}) async {},
      openWallet: (_, _) async {},
    );
    return MaterialApp(
      theme: AppTheme.themeData(AppThemeType.light),
      localizationsDelegates: const [
        ScanAnythingLocalizations.delegate,
        bullUiLocalizationsDelegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: BlocProvider(
        create: (_) => ScanAnythingCubit(
          classify: classify,
          explorer: explorer,
          capabilities: ScanningCapabilities(
            cameraAvailable: () => false,
            nfcAvailable: () async => false,
          ),
        ),
        child: ScanAnythingView(actions: actions),
      ),
    );
  }

  testWidgets('no-camera fallback identifies Ark address and triggers Send', (
    tester,
  ) async {
    String? sent;
    final arkAddress = _bech32m('tark', [1, 0, 1, 2, 3, 4, 5, 6, 7]);

    await tester.pumpWidget(
      buildHarness(arkEnabled: true, onSend: (raw) => sent = raw),
    );
    await tester.pumpAndSettle();

    expect(find.text('Camera not available on this device'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('scan_anything_manual_input')),
      arkAddress,
    );
    await tester.pump();

    await tester.tap(find.text('IDENTIFY TEXT'));
    await tester.pumpAndSettle();

    expect(find.text('Ark Address'), findsOneWidget);
    expect(find.text('SEND VIA ARK'), findsOneWidget);

    await tester.tap(find.text('SEND VIA ARK'));
    await tester.pumpAndSettle();
    expect(sent, arkAddress);
  });

  testWidgets('blocks recovery phrase and shows neither words nor copy button', (
    tester,
  ) async {
    const mnemonic =
        'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
    await tester.pumpWidget(buildHarness(arkEnabled: true));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('scan_anything_manual_input')),
      mnemonic,
    );
    await tester.pump();
    await tester.tap(find.text('IDENTIFY TEXT'));
    await tester.pumpAndSettle();

    expect(find.text('Secret Material Detected'), findsOneWidget);
    expect(find.text('Recovery phrase detected'), findsOneWidget);
    expect(find.textContaining('COPY'), findsNothing);
    // The raw mnemonic must not appear inside the sheet OR linger in the input.
    expect(find.textContaining('abandon'), findsNothing);
    expect(find.text('SCAN AGAIN'), findsOneWidget);
  });
}
