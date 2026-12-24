import 'package:bull_exchange/src/exchange_answers.dart';
import 'package:bull_exchange/src/sell/domain/sell_state.dart';
import 'package:bull_exchange/src/sell/sell_wallets.dart';
import 'package:exchange/exchange.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';

/// Reads what the sell flow opens with (and re-reads after a detour): the
/// session account's summary and the app wallets it can sell from.
class LoadSellContextUsecase {
  final Exchange _exchange;
  final WalletInventory? _inventory;

  const LoadSellContextUsecase(this._exchange, {this._inventory});

  Future<Result<SellContext, ExchangeReadFailure>> execute(
    ExchangeSession session,
  ) async {
    final summary = readOfResult(
      await _exchange.getUserSummary(session.environment),
    );
    final inventory = _inventory;
    // The account's own answer comes first: a rejected session ends the
    // flow whatever the wallets say.
    final listed = summary is Ok<UserSummary, ExchangeReadFailure>
        ? (inventory == null
              ? const <SellWallet>[]
              : await sellWalletsOf(
                  inventory: inventory,
                  environment: session.environment,
                )())
        : null;
    return switch (summary) {
      Ok(:final value) =>
        listed == null
            ? const Err(
                ExchangeUnreachableFailure('sell wallets', isNetwork: false),
              )
            : Ok(SellContext(value, wallets: listed)),
      Err(failure: ExchangeMissingFailure()) => const Err(
        ExchangeMissingFailure(),
      ),
      Err(
        failure: ExchangeUnreachableFailure(:final reason, :final isNetwork),
      ) =>
        Err(ExchangeUnreachableFailure(reason, isNetwork: isNetwork)),
      Err(failure: ExchangeSessionRejectedFailure(:final why)) => Err(
        ExchangeSessionRejectedFailure(why),
      ),
      Err(failure: ExchangeMalformedFailure(:final reason)) => Err(
        ExchangeMalformedFailure(reason),
      ),
    };
  }
}
