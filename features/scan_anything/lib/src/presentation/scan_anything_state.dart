import 'package:meta/meta.dart';

import '../domain/scan_anything_failure.dart';
import '../domain/scan_result.dart';

@immutable
final class ScanAnythingState {
  final bool cameraAvailable;
  final bool nfcAvailable;
  final bool manualEntry;
  final bool classifying;
  final ScanResult? result;
  final int selectedSignerAccountIndex;
  final ScanAnythingFailure? failure;

  const ScanAnythingState({
    required this.cameraAvailable,
    this.nfcAvailable = false,
    this.manualEntry = false,
    this.classifying = false,
    this.result,
    this.selectedSignerAccountIndex = 0,
    this.failure,
  });

  ScanAnythingState copyWith({
    bool? cameraAvailable,
    bool? nfcAvailable,
    bool? manualEntry,
    bool? classifying,
    ScanResult? result,
    bool clearResult = false,
    int? selectedSignerAccountIndex,
    ScanAnythingFailure? failure,
    bool clearFailure = false,
  }) => ScanAnythingState(
    cameraAvailable: cameraAvailable ?? this.cameraAvailable,
    nfcAvailable: nfcAvailable ?? this.nfcAvailable,
    manualEntry: manualEntry ?? this.manualEntry,
    classifying: classifying ?? this.classifying,
    result: clearResult ? null : result ?? this.result,
    selectedSignerAccountIndex:
        selectedSignerAccountIndex ?? this.selectedSignerAccountIndex,
    failure: clearFailure ? null : failure ?? this.failure,
  );
}
