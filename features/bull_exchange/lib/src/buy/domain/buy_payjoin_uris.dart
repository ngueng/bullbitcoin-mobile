import 'package:bull_exchange/src/buy/domain/buy_state.dart';
import 'package:exchange/exchange.dart';

/// The payjoin URI each buy create attached, by order and by request: some
/// exchange replies don't echo it, and the done page and the release read
/// it. One per flow, shared by the buy order use cases.
final class BuyPayjoinUris {
  final _byOrder = <String, String>{};
  final _byRequest = <BuyRequest, String>{};
  final _sessionByOrder = <String, String>{};
  final _sessionByRequest = <BuyRequest, String>{};

  /// The create of [orderId] attached [bip21] and optional [sessionId].
  void attachToOrder(String orderId, String bip21, {String? sessionId}) {
    _byOrder[orderId] = bip21;
    if (sessionId != null) _sessionByOrder[orderId] = sessionId;
  }

  /// The create of [request] attached [bip21] (and optional [sessionId]) but
  /// its outcome is unknown: the order may exist and pay through this receiver.
  void attachToRequest(
    BuyRequest request,
    String bip21, {
    String? sessionId,
  }) {
    _byRequest[request] = bip21;
    if (sessionId != null) _sessionByRequest[request] = sessionId;
  }

  /// [orderId] is the order an unknown create of [request] made: it takes
  /// the URI and payjoin session id that create attached.
  void adopt(BuyRequest request, String orderId) {
    if (_byRequest[request] case final bip21?) _byOrder[orderId] = bip21;
    if (_sessionByRequest[request] case final sessionId?) {
      _sessionByOrder[orderId] = sessionId;
    }
  }

  /// The payjoin session id attached to [orderId], when known.
  String? sessionIdForOrder(String orderId) => _sessionByOrder[orderId];

  /// [order] with the URI its create attached, when the reply didn't echo
  /// it.
  BuyOrder withBip21(BuyOrder order) {
    final bip21 = _byOrder[order.orderId];
    return bip21 != null && order.bip21URI == null
        ? order.copyWith(bip21URI: bip21)
        : order;
  }
}
