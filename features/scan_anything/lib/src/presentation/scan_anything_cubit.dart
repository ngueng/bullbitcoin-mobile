import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:bull_logger/bull_logger.dart';
import 'package:primitives/primitives.dart';
import 'package:scanning/scanning.dart' show ScanningCapabilities;

import '../domain/classify_scan_usecase.dart';
import '../domain/open_scan_explorer_usecase.dart';
import '../domain/scan_anything_failure.dart';
import '../domain/scan_result.dart';
import 'scan_anything_state.dart';

final class ScanAnythingCubit extends Cubit<ScanAnythingState> {
  final ClassifyScanUsecase _classify;
  final OpenScanExplorerUsecase _explorer;
  final ScanningCapabilities _capabilities;

  ScanAnythingCubit({
    required this._classify,
    required this._explorer,
    ScanningCapabilities capabilities = const ScanningCapabilities(),
  }) : _capabilities = capabilities,
       super(
         ScanAnythingState(
           cameraAvailable: capabilities.isCameraAvailable,
           manualEntry: !capabilities.isCameraAvailable,
         ),
       ) {
    unawaited(_loadCapabilities());
  }

  Future<void> _loadCapabilities() async {
    final nfc = await _capabilities.isNfcAvailable();
    if (!isClosed) emit(state.copyWith(nfcAvailable: nfc));
  }

  void toggleManualEntry(bool manual) {
    if (isClosed) return;
    emit(state.copyWith(manualEntry: manual || !state.cameraAvailable));
  }

  void selectSignerAccount(int index) {
    if (isClosed) return;
    emit(state.copyWith(selectedSignerAccountIndex: index));
  }

  void clearResult() {
    if (isClosed) return;
    emit(
      state.copyWith(
        clearResult: true,
        clearFailure: true,
        selectedSignerAccountIndex: 0,
      ),
    );
  }

  Future<ScanResult?> classify(String raw) async {
    if (state.classifying || isClosed) return null;
    if (raw.trim().isEmpty) return null;
    emit(state.copyWith(classifying: true, clearFailure: true));
    try {
      final result = await _classify.execute(raw);
      if (isClosed) return null;
      emit(
        state.copyWith(
          classifying: false,
          result: result,
          selectedSignerAccountIndex: 0,
        ),
      );
      return result;
    } on Exception catch (error) {
      log.warning('Failed to classify scanned input', error: error.runtimeType);
      if (isClosed) return null;
      emit(
        state.copyWith(
          classifying: false,
          failure: ScanAnythingUnexpectedFailure(error.runtimeType.toString()),
        ),
      );
      return null;
    }
  }

  Future<Result<Uri, ScanAnythingFailure>> addressExplorerUrl(
    String address, {
    required Network network,
  }) => _explorer.address(address, network: network);

  Future<Result<Uri, ScanAnythingFailure>> transactionExplorerUrl(
    String txid, {
    required Network network,
  }) => _explorer.transaction(txid, network: network);
}
