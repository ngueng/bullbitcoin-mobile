import 'package:mempool/mempool.dart';
import 'package:meta/meta.dart';
import 'package:primitives/primitives.dart';

import 'scan_anything_failure.dart';

/// Builds explorer links on the user's configured Mempool server.
final class OpenScanExplorerUsecase {
  final MempoolLinks Function() _links;

  const OpenScanExplorerUsecase({required this._links});

  @useResult
  Future<Result<Uri, ScanAnythingFailure>> address(
    String address, {
    required Network network,
  }) async {
    final result = await _links().address(address, network: network);
    return result.mapErr((_) => const ScanAnythingExplorerUnavailableFailure());
  }

  @useResult
  Future<Result<Uri, ScanAnythingFailure>> transaction(
    String txid, {
    required Network network,
  }) async {
    final result = await _links().transaction(txid, network: network);
    return result.mapErr((_) => const ScanAnythingExplorerUnavailableFailure());
  }
}
