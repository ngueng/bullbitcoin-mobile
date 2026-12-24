import 'package:bull_logger/bull_logger.dart';
import 'package:exchange/exchange.dart';
import 'package:exchange/steps.dart' show PayinFromAppWallet;
import 'package:primitives/primitives.dart';

/// Reads what [PayinFromAppWallet] can sell now, in sats: its unfrozen coins
/// less a fee reserve at the network's fastest rate;
/// [ExchangeWalletCoinsUnavailableFailure] when it cannot be read.
class GetSellMaxUsecase {
  final Future<int?> Function(PayinFromAppWallet source) _max;

  const GetSellMaxUsecase(this._max);

  Future<Result<int, ExchangeWalletCoinsUnavailableFailure>> execute(
    PayinFromAppWallet source,
  ) async {
    try {
      final sats = await _max(source);
      if (sats == null) {
        return const Err(ExchangeWalletCoinsUnavailableFailure());
      }
      return Ok(sats);
    } on Exception catch (e) {
      log.warning('Sell max unavailable: ${e.runtimeType}');
      return Err(
        ExchangeWalletCoinsUnavailableFailure(e.runtimeType.toString()),
      );
    }
  }
}
