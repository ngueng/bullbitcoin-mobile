import 'package:primitives/primitives.dart';

/// Recoverable failures owned by Scan Anything.
sealed class ScanAnythingFailure extends Failure {
  const ScanAnythingFailure([super.logMessage]);
}

final class ScanAnythingExplorerUnavailableFailure extends ScanAnythingFailure {
  const ScanAnythingExplorerUnavailableFailure()
    : super('explorer link unavailable');
}

final class ScanAnythingUnexpectedFailure extends ScanAnythingFailure {
  const ScanAnythingUnexpectedFailure(super.logMessage);
}
