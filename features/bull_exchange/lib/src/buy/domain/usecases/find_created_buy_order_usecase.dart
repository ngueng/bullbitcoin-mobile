import 'package:bull_exchange/src/buy/domain/buy_state.dart';
import 'package:bull_exchange/src/buy/domain/buy_payjoin_uris.dart';
import 'package:bull_exchange/src/orders/domain/usecases/find_created_order_usecase.dart';
import 'package:bull_logger/bull_logger.dart';
import 'package:bull_payjoin/bull_payjoin.dart';
import 'package:exchange/exchange.dart';
import 'package:primitives/primitives.dart';

/// After a buy create whose outcome is unknown: the shared find of the
/// order it made; a found order takes the payjoin URI that create attached.
class FindCreatedBuyOrderUsecase {
  final FindCreatedOrderUsecase _findCreatedOrder;
  final BuyPayjoinUris _uris;
  final PayjoinSessions? _payjoinSessions;

  const FindCreatedBuyOrderUsecase(
    this._findCreatedOrder,
    this._uris, {
    this._payjoinSessions,
  });

  Future<Result<BuyOrder, ExchangeReadFailure>> execute(
    ExchangeSession session,
    BuyRequest request,
    DateTime sentAt,
  ) async {
    final read = await _findCreatedOrder.execute<BuyOrder>(
      session,
      request.sent,
      sentAt,
    );
    if (read case Ok(value: final found)) {
      _uris.adopt(request, found.orderId);
      if (_uris.sessionIdForOrder(found.orderId) case final sessionId?) {
        await _linkOrder(
          BitcoinNetwork.fromName(session.environment.name),
          sessionId: sessionId,
          orderId: found.orderId,
        );
      }
      return Ok(_uris.withBip21(found));
    }
    return read;
  }

  Future<void> _linkOrder(
    BitcoinNetwork network, {
    required String sessionId,
    required String orderId,
  }) async {
    final sessions = _payjoinSessions;
    if (sessions == null) return;
    try {
      final result = await sessions.linkExternalId(
        network: network,
        sessionId: sessionId,
        externalId: orderId,
      );
      if (result case Err(:final failure)) {
        log.warning(
          'Recovered buy payjoin order link failed: ${failure.runtimeType}',
        );
      }
    } on Object {
      log.warning('Recovered buy payjoin order link failed');
    }
  }
}
