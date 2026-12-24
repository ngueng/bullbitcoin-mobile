import 'package:bull_exchange/src/sell/domain/sell_state.dart';
import 'package:bull_exchange/src/sell/domain/usecases/load_sell_context_usecase.dart';
import 'package:exchange/exchange.dart';
import 'package:exchange/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:secrets/testing.dart';

import '../../sell_fixtures.dart';

final class _TestInventory extends Fake implements WalletInventory {
  final Map<Network, List<WalletRegistration>> wallets;
  final asked = <Network>[];

  _TestInventory(this.wallets);

  @override
  Future<Result<WalletSelection, SecretFailure>> walletsForNetwork(
    Network network,
  ) async {
    asked.add(network);
    return switch (wallets[network]) {
      final listed? => Ok(walletSelectionForTesting(listed)),
      null => const Err(WalletRegistrationNotFoundFailure()),
    };
  }
}

final _local = walletRegistrationForTesting(
  id: 'w-btc',
  network: BitcoinNetwork.mainnet,
  label: 'Savings',
  signer: WalletSigner.local,
);
final _watchOnly = walletRegistrationForTesting(
  id: 'w-watch',
  network: BitcoinNetwork.mainnet,
);
final _liquid = walletRegistrationForTesting(
  id: 'w-lq',
  network: LiquidNetwork.mainnet,
  isDefault: true,
  signer: WalletSigner.local,
);

void main() {
  test(
    'opens with the session account summary and local app wallets',
    () async {
      final asked = <ExchangeEnvironment?>[];
      final inventory = _TestInventory({
        BitcoinNetwork.mainnet: [_local, _watchOnly],
        LiquidNetwork.mainnet: [_liquid],
      });
      final read = await LoadSellContextUsecase(
        exchangeForTesting(
          getUserSummary: (environment) async {
            asked.add(environment);
            return Ok(sellSummary);
          },
          access: fixedAccessForTesting(ExchangeAccessSignedIn(sellSession)),
        ),
        inventory: inventory,
      ).execute(sellSession);
      final context = (read as Ok<SellContext, ExchangeReadFailure>).value;
      expect(context.summary, sellSummary);
      expect(context.wallets, const [
        SellWallet(
          walletId: 'w-btc',
          rail: BtcNetwork.bitcoin,
          label: 'Savings',
        ),
        SellWallet(walletId: 'w-lq', rail: BtcNetwork.liquid, isDefault: true),
      ]);
      expect(asked, [ExchangeEnvironment.mainnet]);
      expect(inventory.asked, [BitcoinNetwork.mainnet, LiquidNetwork.mainnet]);
    },
  );

  test('unreadable wallets are unreachable, even with a summary', () async {
    final read = await LoadSellContextUsecase(
      exchangeForTesting(getUserSummary: (_) async => Ok(sellSummary)),
      inventory: _TestInventory({
        BitcoinNetwork.mainnet: [_local],
      }),
    ).execute(sellSession);
    expect(
      read,
      isA<Err<SellContext, ExchangeReadFailure>>().having(
        (r) => r.failure,
        'failure',
        isA<ExchangeUnreachableFailure>()
            .having((r) => r.reason, 'reason', 'sell wallets')
            .having((r) => r.isNetwork, 'isNetwork', isFalse),
      ),
    );
  });

  test('a failed summary read is the answer', () async {
    final read = await LoadSellContextUsecase(
      exchangeForTesting(
        getUserSummary: (_) async => const Err(
          ExchangeSessionRejectedFailure(ExchangeSessionRejection.server),
        ),
      ),
      inventory: _TestInventory(const {}),
    ).execute(sellSession);
    expect(
      read,
      isA<Err<SellContext, ExchangeReadFailure>>().having(
        (r) => r.failure,
        'failure',
        isA<ExchangeSessionRejectedFailure>(),
      ),
    );
  });
}
