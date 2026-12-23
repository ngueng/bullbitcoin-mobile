import 'package:primitives/primitives.dart' show NetworkEnv;

import 'src/domain/detect_payment_on_any_network_usecase.dart';
import 'src/domain/payment_destination.dart';
import 'src/domain/validate_payment_destination_usecase.dart';

export 'src/domain/detect_bitcoin_string_usecase.dart'
    show DetectBitcoinStringUsecase;
export 'src/domain/detect_payment_on_any_network_usecase.dart'
    show DetectedPaymentRequest;
export 'src/domain/payment_destination.dart';
export 'src/widgets/full_screen_scanner_view.dart';
export 'src/widgets/payment_destination_field.dart'
    show PaymentDestinationField;

/// Shared destination validation; never resolves an invoice or sends funds.
final class PaymentDestinations {
  const PaymentDestinations();

  Future<PaymentDestination?> validate(
    String raw, {
    required Set<PaymentDestinationType> acceptedTypes,
    bool allowLnurl = true,
  }) => const ValidatePaymentDestinationUsecase().execute(
    raw,
    acceptedTypes: acceptedTypes,
    allowLnurl: allowLnurl,
  );

  Future<DetectedPaymentRequest?> detectOnAnyNetwork(
    String raw, {
    NetworkEnv? preferredEnvironment,
  }) => const DetectPaymentOnAnyNetworkUsecase().execute(
    raw,
    preferredEnvironment: preferredEnvironment,
  );
}
