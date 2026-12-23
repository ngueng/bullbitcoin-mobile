import 'outpoint.dart';

/// Data-only Send entry intent. The host supplies its wallet identity type.
final class SendRouteArgs<Wallet extends Object> {
  final Wallet? wallet;
  final bool isSpMode;
  final Set<Outpoint> selectedOutpoints;
  final bool isSweep;
  final String? initialPaymentRequest;

  const SendRouteArgs({
    this.wallet,
    this.isSpMode = false,
    this.initialPaymentRequest,
  }) : selectedOutpoints = const {},
       isSweep = false;

  const SendRouteArgs.sp({this.initialPaymentRequest})
    : wallet = null,
      isSpMode = true,
      selectedOutpoints = const {},
      isSweep = false;

  SendRouteArgs.selected({
    required Wallet this.wallet,
    required Set<Outpoint> outpoints,
  }) : isSpMode = false,
       selectedOutpoints = Set.unmodifiable(outpoints),
       isSweep = false,
       initialPaymentRequest = null {
    _validate();
  }

  SendRouteArgs.sweep({
    required Wallet this.wallet,
    required Set<Outpoint> outpoints,
  }) : isSpMode = false,
       selectedOutpoints = Set.unmodifiable(outpoints),
       isSweep = true,
       initialPaymentRequest = null {
    _validate();
  }

  void _validate() {
    if (selectedOutpoints.isEmpty) {
      throw ArgumentError.value(
        selectedOutpoints,
        'outpoints',
        'must not be empty',
      );
    }
  }
}
