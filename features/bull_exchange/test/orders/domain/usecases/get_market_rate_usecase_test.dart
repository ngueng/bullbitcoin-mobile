import 'package:bull_exchange/src/orders/domain/usecases/get_market_rate_usecase.dart';
import 'package:exchange/exchange.dart';
import 'package:exchange/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primitives/primitives.dart';

final class _LimitOrders extends Fake implements LimitOrdersRepository {
  final Result<LimitOrderRate, ExchangeFailure> answer;
  final asked = <String>[];
  final askedSell = <String>[];

  _LimitOrders(this.answer);

  @override
  Future<Result<LimitOrderRate, ExchangeFailure>> getRate(
    ExchangeSession session,
    String currencyCode,
  ) async {
    asked.add(currencyCode);
    return answer;
  }

  @override
  Future<Result<LimitOrderRate, ExchangeFailure>> getSellRate(
    ExchangeSession session,
    String currencyCode,
  ) async {
    askedSell.add(currencyCode);
    return answer;
  }
}

const _session = ExchangeSession(
  environment: ExchangeEnvironment.mainnet,
  epoch: 1,
  sessionId: 's',
);

void main() {
  test('the rate is the index price in the market currency', () async {
    final orders = _LimitOrders(
      Ok(
        LimitOrderRate(
          currencyCode: 'EUR',
          indexPrice: 90000,
          userPrice: 91000,
        ),
      ),
    );
    final read = await GetMarketRateUsecase(
      exchangeForTesting(limitOrders: orders),
    ).execute(_session, ExchangeCatalog.eur);
    expect(
      read,
      isA<Ok<double, ExchangeReadFailure>>().having(
        (r) => r.value,
        'value',
        90000,
      ),
    );
    expect(orders.asked, ['EUR']);
    expect(orders.askedSell, isEmpty);
  });

  test('buy rate returns the user price from getRate', () async {
    final orders = _LimitOrders(
      Ok(
        LimitOrderRate(
          currencyCode: 'EUR',
          indexPrice: 90000,
          userPrice: 91000,
        ),
      ),
    );
    final read = await GetMarketRateUsecase.buy(
      exchangeForTesting(limitOrders: orders),
    ).execute(_session, ExchangeCatalog.eur);
    expect(
      read,
      isA<Ok<double, ExchangeReadFailure>>().having(
        (r) => r.value,
        'value',
        91000,
      ),
    );
    expect(orders.asked, ['EUR']);
    expect(orders.askedSell, isEmpty);
  });

  test('sell rate returns the user price from getSellRate', () async {
    final orders = _LimitOrders(
      Ok(
        LimitOrderRate(
          currencyCode: 'CAD',
          indexPrice: 120000,
          userPrice: 118500,
        ),
      ),
    );
    final read = await GetMarketRateUsecase.sell(
      exchangeForTesting(limitOrders: orders),
    ).execute(_session, ExchangeCatalog.cad);
    expect(
      read,
      isA<Ok<double, ExchangeReadFailure>>().having(
        (r) => r.value,
        'value',
        118500,
      ),
    );
    expect(orders.asked, isEmpty);
    expect(orders.askedSell, ['CAD']);
  });

  test('a failed read is never a rate', () async {
    final read = await GetMarketRateUsecase(
      exchangeForTesting(
        limitOrders: _LimitOrders(const Err(ExchangeNetworkFailure())),
      ),
    ).execute(_session, ExchangeCatalog.cad);
    expect(
      read,
      isA<Err<double, ExchangeReadFailure>>().having(
        (r) => r.failure,
        'failure',
        isA<ExchangeUnreachableFailure>(),
      ),
    );
  });
}
