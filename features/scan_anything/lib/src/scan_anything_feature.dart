import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mempool/mempool.dart';
import 'package:preferences/preferences.dart' show ActiveEnvironmentReader;
import 'package:primitives/primitives.dart' show Network;
import 'package:scanning/scanning.dart' show ScanningCapabilities;
import 'package:secrets/secrets.dart' show WalletInventory, WalletRegistration;
import 'package:silent/silent.dart' show Silent;
import 'package:wallet_import/wallet_import.dart' show WatchOnlyInput;

import 'domain/classify_scan_usecase.dart';
import 'domain/open_scan_explorer_usecase.dart';
import 'presentation/scan_anything_cubit.dart';
import 'views/scan_anything_view.dart';

enum ScanAnythingRoute {
  scanAnything('/scan-anything');

  final String path;
  const ScanAnythingRoute(this.path);
}

abstract final class ScanAnythingNavigation {
  static Future<void> open(BuildContext context) =>
      context.pushNamed<void>(ScanAnythingRoute.scanAnything.name);
}

/// Host-supplied screen openers so Scan Anything depends on none of the target
/// features and keeps the workspace graph acyclic.
final class ScanActionHandlers {
  final Future<void> Function(BuildContext context, String paymentRequest)
  openSend;
  final Future<void> Function(BuildContext context, String silentAddress)
  openSilentSend;
  final Future<void> Function(
    BuildContext context, {
    required String address,
    required Network network,
  })
  openSwap;
  final Future<void> Function(BuildContext context, String payload)
  openSignedTransaction;
  final Future<void> Function(BuildContext context, WatchOnlyInput input)
  openWatchOnlyImport;
  final Future<void> Function(
    BuildContext context, {
    required String url,
    required bool enableSsl,
  })
  openAddElectrumServer;
  final Future<void> Function(BuildContext context, WalletRegistration wallet)
  openWallet;
  final Future<void> Function(BuildContext context, Uri url)? openExplorerUrl;

  const ScanActionHandlers({
    required this.openSend,
    required this.openSilentSend,
    required this.openSwap,
    required this.openSignedTransaction,
    required this.openWatchOnlyImport,
    required this.openAddElectrumServer,
    required this.openWallet,
    this.openExplorerUrl,
  });
}

/// Mounted Scan Anything feature contributing its GoRouter route.
abstract interface class ScanAnythingFeature {
  List<GoRoute> get routes;

  factory ScanAnythingFeature.mount({
    required ActiveEnvironmentReader Function() environment,
    required WalletInventory Function() inventory,
    required Silent? Function() silent,
    required bool Function() isArkEnabled,
    required MempoolLinks Function() links,
    required Future<bool> Function(Network network) canSwapTo,
    required ScanActionHandlers actions,
    ScanningCapabilities capabilities = const ScanningCapabilities(),
  }) {
    final classify = ClassifyScanUsecase(
      environment: environment,
      inventory: inventory,
      silent: silent,
      isArkEnabled: isArkEnabled,
      canSwapTo: canSwapTo,
    );
    final explorer = OpenScanExplorerUsecase(links: links);
    return _ScanAnythingFeature([
      GoRoute(
        name: ScanAnythingRoute.scanAnything.name,
        path: ScanAnythingRoute.scanAnything.path,
        builder: (_, _) => BlocProvider(
          create: (_) => ScanAnythingCubit(
            classify: classify,
            explorer: explorer,
            capabilities: capabilities,
          ),
          child: ScanAnythingView(actions: actions),
        ),
      ),
    ]);
  }
}

final class _ScanAnythingFeature implements ScanAnythingFeature {
  @override
  final List<GoRoute> routes;

  const _ScanAnythingFeature(this.routes);
}
