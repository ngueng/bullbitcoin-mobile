import 'package:bull_exchange/src/exchange_answers.dart';
import 'package:exchange/exchange.dart';
import 'package:primitives/primitives.dart';

/// Which exchange rate an amount step converts with.
enum MarketRateKind {
  /// The index price of bitcoin in the market's currency.
  indexPrice,

  /// The user buy price of bitcoin in the market's currency.
  buyUserPrice,

  /// The user sell price of bitcoin in the market's currency.
  sellUserPrice,
}

/// Reads a bitcoin rate in [Market]'s currency for an amount step.
class GetMarketRateUsecase {
  final Exchange _exchange;
  final MarketRateKind _kind;

  const GetMarketRateUsecase._(this._exchange, this._kind);

  const GetMarketRateUsecase(Exchange exchange)
    : this._(exchange, MarketRateKind.indexPrice);

  const GetMarketRateUsecase.buy(Exchange exchange)
    : this._(exchange, MarketRateKind.buyUserPrice);

  const GetMarketRateUsecase.sell(Exchange exchange)
    : this._(exchange, MarketRateKind.sellUserPrice);

  Future<Result<double, ExchangeReadFailure>> execute(
    ExchangeSession session,
    Market market,
  ) async {
    final result = switch (_kind) {
      MarketRateKind.indexPrice || MarketRateKind.buyUserPrice =>
        await _exchange.limitOrders.getRate(session, market.currency.code),
      MarketRateKind.sellUserPrice => await _exchange.limitOrders.getSellRate(
        session,
        market.currency.code,
      ),
    };
    return switch (result) {
      Ok(:final value) => Ok(switch (_kind) {
        MarketRateKind.indexPrice => value.indexPrice,
        MarketRateKind.buyUserPrice ||
        MarketRateKind.sellUserPrice => value.userPrice,
      }),
      Err(:final failure) => readOfExchangeFailure(failure),
    };
  }
}
