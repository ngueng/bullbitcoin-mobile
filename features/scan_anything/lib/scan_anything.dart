/// Universal QR, NFC, and clipboard scanner with safe wallet actions.
library;

export 'generated/l10n/scan_anything_localizations.dart'
    show ScanAnythingLocalizations;
export 'src/domain/scan_anything_failure.dart';
export 'src/domain/scan_result.dart';
export 'src/domain/secret_detector.dart'
    show DetectedSecretKind, SecretDetector;
export 'src/scan_anything_feature.dart'
    show
        ScanActionHandlers,
        ScanAnythingFeature,
        ScanAnythingNavigation,
        ScanAnythingRoute;
