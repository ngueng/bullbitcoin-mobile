import 'package:bull_payjoin/bull_payjoin.dart';
import 'package:exchange/exchange.dart'
    show ExchangeWalletCoinsUnavailableFailure;
import 'package:exchange/steps.dart';
import 'package:fees/fees.dart';
import 'package:labels/labels.dart';
import 'package:primitives/primitives.dart';
import 'package:secrets/secrets.dart';
import 'package:spend/spend.dart';
import 'package:sync/sync.dart' show Coin, SyncFailure, Wallet, WalletKey;

/// The wallet side of a sell or pay payin. [coins] lists a wallet's coins.
typedef PayinWalletServices = ({
  Spend spend,
  Fees fees,
  PayjoinPolicyAccess payjoinPolicy,
  PayjoinSender payjoinSender,
  PayjoinSessions payjoinSessions,
  Labels labels,
  Future<Result<List<Coin>, ExchangeWalletCoinsUnavailableFailure>> Function(
    String walletId,
  )
  coins,
});

/// Unfrozen candidates for a wallet this device signs for. A stale list may
/// populate the picker; spend preview and preparation check the inputs again.
Future<Result<List<Coin>, ExchangeWalletCoinsUnavailableFailure>> Function(
  String walletId,
)
walletCoinsOf(
  WalletInventory inventory, {
  required Future<Result<Wallet, SyncFailure>> Function(WalletKey) openWallet,
  required Future<Result<Wallet, SyncFailure>> Function(WalletKey) loadWallet,
}) => (walletId) async {
  switch (await inventory.readWallet(walletId)) {
    case Ok(
          value: WalletRegistration(
            :final id,
            :final network,
            signer: WalletSigner.local,
          ),
        )
        when id == walletId:
      final key = WalletKey(id: id, network: network);
      switch (await openWallet(key)) {
        case Ok(:final value) when value.key == key:
          if (value.snapshot?.coins case final partition?) {
            return Ok(partition.spendable.toList(growable: false));
          }
        case Ok() || Err():
          return const Err(
            ExchangeWalletCoinsUnavailableFailure('wallet not opened'),
          );
      }
      // No usable publication yet: explicitly hydrate or retry the policy.
      switch (await loadWallet(key)) {
        case Ok(:final value) when value.key == key:
          if (value.snapshot?.coins case final partition?) {
            return Ok(partition.spendable.toList(growable: false));
          }
          return const Err(
            ExchangeWalletCoinsUnavailableFailure('coins unreadable'),
          );
        case Ok() || Err():
          return const Err(
            ExchangeWalletCoinsUnavailableFailure('wallet not opened'),
          );
      }
    case Ok():
      return const Err(
        ExchangeWalletCoinsUnavailableFailure('not signed on this device'),
      );
    case Err():
      return const Err(ExchangeWalletCoinsUnavailableFailure('not listed'));
  }
};

/// The wallet fee of a payin's chosen [fee].
NetworkFee networkFeeOf(PayinFee fee) => switch (fee) {
  PayinFeeRate(:final satPerKwu) => NetworkFee.relativeSatPerKwu(satPerKwu),
  PayinFeeAbsolute(:final sats) => NetworkFee.absolute(sats),
  PayinFeeNetworkMinimum() => NetworkFeeRelayPolicy.minRelay,
};

/// The payin fee of a wallet [fee].
PayinFee payinFeeOf(NetworkFee fee) => switch (fee) {
  RelativeFee(:final satPerKwu) => PayinFeeRate(satPerKwu),
  AbsoluteFee(:final sats) => PayinFeeAbsolute(sats),
};
