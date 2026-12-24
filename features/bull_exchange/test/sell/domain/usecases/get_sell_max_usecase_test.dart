import 'package:bull_exchange/src/sell/domain/usecases/get_sell_max_usecase.dart';
import 'package:exchange/exchange.dart';
import 'package:exchange/steps.dart' show PayinFromAppWallet;
import 'package:flutter_test/flutter_test.dart';
import 'package:primitives/primitives.dart';

import '../../sell_fixtures.dart';

void main() {
  test('answers the sats the wallet can sell', () async {
    final asked = <PayinFromAppWallet>[];
    final read = await GetSellMaxUsecase((source) async {
      asked.add(source);
      return 150000;
    }).execute(sellAppWallet);
    expect(
      read,
      isA<Ok<int, ExchangeWalletCoinsUnavailableFailure>>().having(
        (r) => r.value,
        'value',
        150000,
      ),
    );
    expect(asked, [sellAppWallet]);
  });

  test('null or a thrown exception answers an unavailable failure', () async {
    expect(
      await GetSellMaxUsecase((_) async => null).execute(sellAppWallet),
      isA<Err<int, ExchangeWalletCoinsUnavailableFailure>>(),
    );
    expect(
      await GetSellMaxUsecase((_) async => throw Exception('fee service down'))
          .execute(sellAppWallet),
      isA<Err<int, ExchangeWalletCoinsUnavailableFailure>>(),
    );
  });
}
