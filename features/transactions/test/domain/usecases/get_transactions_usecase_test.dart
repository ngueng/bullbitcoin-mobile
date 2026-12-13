import 'dart:typed_data';

import 'package:bull_payjoin/bull_payjoin.dart';
import 'package:exchange/exchange.dart';
import 'package:exchange/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:preferences/preferences.dart';
import 'package:primitives/primitives.dart';
import 'package:swaps/swaps.dart';
import 'package:transactions/testing.dart';

class _MockPreferences extends Mock implements Preferences {}

class _MockWalletTransactionRepository extends Mock
    implements WalletTransactionRepository {}

class _MockSwapStore extends Mock implements SwapStore {}

class _MockPayjoinSessions extends Mock implements PayjoinSessions {}

class _MockOrdersRepository extends Mock implements OrdersRepository {}

class _MockLabelExchangeOrdersUsecase extends Mock
    implements LabelExchangeOrdersUsecase {}

class _MockGetTransactionOrderSwapsUsecase extends Mock
    implements GetTransactionOrderSwapsUsecase {}

List<Transaction> _transactionsOf(
  Result<TransactionHistory, TransactionFailure> result,
) => switch (result) {
  Ok(:final value) => value.transactions,
  Err(:final failure) => fail('expected transactions, got $failure'),
};

WalletTransaction _walletTx({
  required String txId,
  required WalletTransactionDirection direction,
  required int amountSat,
  required List<TransactionOutput> outputs,
  int feeSat = 300,
  String walletId = 'w1',
}) => WalletTransaction(
  walletId: walletId,
  network: BitcoinNetwork.mainnet,
  direction: direction,
  status: WalletTransactionStatus.confirmed,
  txId: txId,
  amountSat: amountSat,
  feeSat: feeSat,
  vsize: 150,
  inputs: const [],
  outputs: outputs,
  isRbf: false,
);

TransactionOutput _output({
  required String txId,
  required int vout,
  required bool isOwn,
  required String address,
}) => TransactionOutput.bitcoin(
  txId: txId,
  vout: vout,
  isOwn: isOwn,
  scriptPubkey: Uint8List(0),
  address: address,
);

SellOrder _sellOrder({
  String orderId = 'sell-1',
  String bitcoinAddress = 'bc1qsellpayin',
  String? bitcoinTransactionId,
  double payinAmount = 0.001,
}) =>
    Order.sell(
          orderId: orderId,
          orderType: OrderType.sell,
          message: OrderMessage(code: '', message: ''),
          orderNumber: 1,
          payinAmount: payinAmount,
          payinCurrency: 'BTC',
          payoutAmount: 100,
          payoutCurrency: 'CAD',
          payinMethod: OrderPaymentMethod.bitcoin,
          payoutMethod: OrderPaymentMethod.cadBalance,
          orderStatus: OrderStatus.inProgress,
          payinStatus: OrderPayinStatus.inProgress,
          payoutStatus: OrderPayoutStatus.notStarted,
          createdAt: DateTime.utc(2026, 12, 13, 10),
          bitcoinAddress: bitcoinAddress,
          bitcoinTransactionId: bitcoinTransactionId,
          isTestnet: false,
        )
        as SellOrder;

BuyOrder _buyOrder({
  String orderId = 'buy-1',
  String bitcoinAddress = 'bc1qbuyreceive',
  String? bitcoinTransactionId,
  double payoutAmount = 0.001,
}) =>
    Order.buy(
          orderId: orderId,
          orderType: OrderType.buy,
          message: OrderMessage(code: '', message: ''),
          orderNumber: 2,
          payinAmount: 100,
          payinCurrency: 'CAD',
          payoutAmount: payoutAmount,
          payoutCurrency: 'BTC',
          payinMethod: OrderPaymentMethod.cadBalance,
          payoutMethod: OrderPaymentMethod.bitcoin,
          orderStatus: OrderStatus.inProgress,
          payinStatus: OrderPayinStatus.completed,
          payoutStatus: OrderPayoutStatus.inProgress,
          createdAt: DateTime.utc(2026, 12, 13, 10),
          bitcoinAddress: bitcoinAddress,
          bitcoinTransactionId: bitcoinTransactionId,
          isTestnet: false,
        )
        as BuyOrder;

FiatPaymentOrder _payOrder({
  String orderId = 'pay-1',
  String bitcoinAddress = 'bc1qfiatpayin',
  String? bitcoinTransactionId,
  double payinAmount = 0.001,
}) =>
    Order.fiatPayment(
          orderId: orderId,
          orderType: OrderType.fiatPayment,
          message: OrderMessage(code: '', message: ''),
          orderNumber: 3,
          payinAmount: payinAmount,
          payinCurrency: 'BTC',
          payoutAmount: 100,
          payoutCurrency: 'CAD',
          payinMethod: OrderPaymentMethod.bitcoin,
          payoutMethod: OrderPaymentMethod.eTransfer,
          orderStatus: OrderStatus.inProgress,
          payinStatus: OrderPayinStatus.inProgress,
          payoutStatus: OrderPayoutStatus.notStarted,
          createdAt: DateTime.utc(2026, 12, 13, 10),
          bitcoinAddress: bitcoinAddress,
          bitcoinTransactionId: bitcoinTransactionId,
          isTestnet: false,
        )
        as FiatPaymentOrder;

void main() {
  late _MockPreferences preferences;
  late _MockWalletTransactionRepository walletTransactions;
  late _MockSwapStore swapStore;
  late _MockPayjoinSessions payjoinSessions;
  late _MockOrdersRepository ordersRepository;
  late _MockLabelExchangeOrdersUsecase labelOrders;
  late _MockGetTransactionOrderSwapsUsecase orderSwaps;
  late GetTransactionsUsecase usecase;

  setUpAll(() {
    registerFallbackValue(PayjoinSessionFilter());
    registerFallbackValue(BitcoinNetwork.mainnet);
  });

  setUp(() {
    preferences = _MockPreferences();
    walletTransactions = _MockWalletTransactionRepository();
    swapStore = _MockSwapStore();
    payjoinSessions = _MockPayjoinSessions();
    ordersRepository = _MockOrdersRepository();
    labelOrders = _MockLabelExchangeOrdersUsecase();
    orderSwaps = _MockGetTransactionOrderSwapsUsecase();

    when(() => preferences.fetch()).thenAnswer(
      (_) async => const Ok(
        SettingsEntity(
          environment: Environment.mainnet,
          bitcoinUnit: BitcoinUnit.sats,
          currencyCode: 'CAD',
        ),
      ),
    );
    when(
      () => walletTransactions.getWalletTransactions(
        walletId: any(named: 'walletId'),
        sync: any(named: 'sync'),
        environment: any(named: 'environment'),
      ),
    ).thenAnswer((_) async => const Ok([]));
    when(
      () => payjoinSessions.list(any()),
    ).thenAnswer((_) async => const Ok([]));
    when(
      () => payjoinSessions.externalLinks(network: any(named: 'network')),
    ).thenAnswer((_) async => const Ok(<String, String>{}));
    when(
      () => swapStore.all(walletId: any(named: 'walletId')),
    ).thenAnswer((_) async => const Ok([]));
    when(
      () => ordersRepository.getOrders(),
    ).thenAnswer((_) async => const Ok([]));
    when(
      () => labelOrders.execute(orders: any(named: 'orders')),
    ).thenAnswer((_) async {});
    when(
      () => orderSwaps.execute(walletId: any(named: 'walletId')),
    ).thenAnswer((_) async => const Ok([]));

    usecase = GetTransactionsUsecase(
      settingsRepository: preferences,
      walletTransactionRepository: walletTransactions,
      swapStore: swapStore,
      payjoinSessions: payjoinSessions,
      exchange: exchangeForTesting(orders: (_) => ordersRepository),
      labelExchangeOrdersUsecase: labelOrders,
      getTransactionOrderSwapsUsecase: orderSwaps,
    );
  });

  test(
    'merges a sell order when its address appears on a non-first output',
    () async {
      final tx = _walletTx(
        txId: 'sell-tx-1',
        direction: WalletTransactionDirection.outgoing,
        amountSat: 100000,
        outputs: [
          _output(
            txId: 'sell-tx-1',
            vout: 0,
            isOwn: false,
            address: 'bc1qreceiverextraoutput',
          ),
          _output(
            txId: 'sell-tx-1',
            vout: 1,
            isOwn: false,
            address: 'bc1qsellpayin',
          ),
          _output(
            txId: 'sell-tx-1',
            vout: 2,
            isOwn: true,
            address: 'bc1qmychange',
          ),
        ],
      );
      final order = _sellOrder(
        orderId: 'sell-1',
        bitcoinAddress: 'bc1qsellpayin',
        bitcoinTransactionId: 'sell-tx-1',
      );
      when(
        () => walletTransactions.getWalletTransactions(
          walletId: any(named: 'walletId'),
          sync: any(named: 'sync'),
          environment: any(named: 'environment'),
        ),
      ).thenAnswer((_) async => Ok([tx]));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(1));
      expect(transactions.single.walletTransaction, tx);
      expect(transactions.single.order, order);
    },
  );

  test(
    'merges a completed sell payjoin when the order still holds originalTxId',
    () async {
      final tx = _walletTx(
        txId: 'pj-proposal-tx',
        direction: WalletTransactionDirection.outgoing,
        amountSat: 100000,
        outputs: [
          _output(
            txId: 'pj-proposal-tx',
            vout: 0,
            isOwn: false,
            address: 'bc1qreceiverextra',
          ),
          _output(
            txId: 'pj-proposal-tx',
            vout: 1,
            isOwn: false,
            address: 'bc1qsellpayin',
          ),
        ],
      );
      final sender = PayjoinSenderSession(
        status: PayjoinStatus.completed,
        uri: 'pj-sell-1',
        network: BitcoinNetwork.mainnet,
        walletId: 'w1',
        createdAt: DateTime.utc(2026, 12, 13, 10),
        expiresAt: DateTime.utc(2026, 12, 13, 11),
        amount: Sats.fromInt(100000),
        originalTransactionId: 'original-sell-tx',
        transactionId: 'pj-proposal-tx',
      );
      final order = _sellOrder(
        orderId: 'sell-1',
        bitcoinAddress: 'bc1qsellpayin',
        bitcoinTransactionId: 'original-sell-tx',
      );
      when(
        () => walletTransactions.getWalletTransactions(
          walletId: any(named: 'walletId'),
          sync: any(named: 'sync'),
          environment: any(named: 'environment'),
        ),
      ).thenAnswer((_) async => Ok([tx]));
      when(
        () => payjoinSessions.list(any()),
      ).thenAnswer((_) async => Ok([sender]));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(1));
      expect(transactions.single.walletTransaction, tx);
      expect(transactions.single.payjoin, sender);
      expect(transactions.single.order, order);
    },
  );

  test(
    'merges an unbroadcasted buy payjoin with its linked order before txid syncs',
    () async {
      final receiver = PayjoinReceiverSession(
        status: PayjoinStatus.requested,
        id: 'pj-buy-1',
        network: BitcoinNetwork.mainnet,
        walletId: 'w1',
        createdAt: DateTime.utc(2026, 12, 13, 10),
        expiresAt: DateTime.utc(2026, 12, 13, 11),
        payjoinUri: 'bitcoin:bc1qbuyreceive?pj=https://relay.example/buy',
      );
      final order = _buyOrder(
        orderId: 'buy-1',
        bitcoinAddress: 'bc1qbuyreceive',
      );
      when(
        () => payjoinSessions.list(any()),
      ).thenAnswer((_) async => Ok([receiver]));
      when(
        () => payjoinSessions.externalLinks(network: BitcoinNetwork.mainnet),
      ).thenAnswer((_) async => const Ok({'pj-buy-1': 'buy-1'}));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(1));
      expect(transactions.single.walletTransaction, isNull);
      expect(transactions.single.payjoin, receiver);
      expect(transactions.single.order, order);
    },
  );

  test(
    'merges an unbroadcasted pay order with its linked sender payjoin session',
    () async {
      final sender = PayjoinSenderSession(
        status: PayjoinStatus.started,
        uri: 'pj-pay-1',
        network: BitcoinNetwork.mainnet,
        walletId: 'w1',
        createdAt: DateTime.utc(2026, 12, 13, 10),
        expiresAt: DateTime.utc(2026, 12, 13, 11),
        amount: Sats.fromInt(100000),
        originalTransactionId: 'orig-pay-tx',
      );
      final order = _payOrder(
        orderId: 'pay-1',
        bitcoinAddress: 'bc1qfiatpayin',
      );
      when(
        () => payjoinSessions.list(any()),
      ).thenAnswer((_) async => Ok([sender]));
      when(
        () => payjoinSessions.externalLinks(network: BitcoinNetwork.mainnet),
      ).thenAnswer((_) async => const Ok({'pj-pay-1': 'pay-1'}));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(1));
      expect(transactions.single.walletTransaction, isNull);
      expect(transactions.single.payjoin, sender);
      expect(transactions.single.order, order);
    },
  );

  test(
    'merges a broadcasted buy payjoin via external link even with receiver fee contribution',
    () async {
      final tx = _walletTx(
        txId: 'pj-buy-tx',
        direction: WalletTransactionDirection.incoming,
        amountSat: 99750,
        feeSat: 400,
        outputs: [
          _output(
            txId: 'pj-buy-tx',
            vout: 0,
            isOwn: true,
            address: 'bc1qbuyreceive',
          ),
        ],
      );
      final receiver = PayjoinReceiverSession(
        status: PayjoinStatus.completed,
        id: 'pj-buy-2',
        network: BitcoinNetwork.mainnet,
        walletId: 'w1',
        createdAt: DateTime.utc(2026, 12, 13, 10),
        expiresAt: DateTime.utc(2026, 12, 13, 11),
        payjoinUri: 'bitcoin:bc1qbuyreceive?pj=https://relay.example/buy2',
        amount: Sats.fromInt(100000),
        originalTransactionId: 'orig-buy-tx',
        transactionId: 'pj-buy-tx',
      );
      final order = _buyOrder(
        orderId: 'buy-2',
        bitcoinAddress: 'bc1qbuyreceive',
        payoutAmount: 0.001,
      );
      when(
        () => walletTransactions.getWalletTransactions(
          walletId: any(named: 'walletId'),
          sync: any(named: 'sync'),
          environment: any(named: 'environment'),
        ),
      ).thenAnswer((_) async => Ok([tx]));
      when(
        () => payjoinSessions.list(any()),
      ).thenAnswer((_) async => Ok([receiver]));
      when(
        () => payjoinSessions.externalLinks(network: BitcoinNetwork.mainnet),
      ).thenAnswer((_) async => const Ok({'pj-buy-2': 'buy-2'}));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(1));
      expect(transactions.single.walletTransaction, tx);
      expect(transactions.single.payjoin, receiver);
      expect(transactions.single.order, order);
    },
  );

  test(
    'leaves an order unmerged when none of the wallet outputs pay its address',
    () async {
      final tx = _walletTx(
        txId: 'sell-tx-2',
        direction: WalletTransactionDirection.outgoing,
        amountSat: 100000,
        outputs: [
          _output(
            txId: 'sell-tx-2',
            vout: 0,
            isOwn: false,
            address: 'bc1qsomeoneelse',
          ),
        ],
      );
      final order = _sellOrder(
        orderId: 'sell-2',
        bitcoinAddress: 'bc1qsellpayin',
        bitcoinTransactionId: 'sell-tx-2',
      );
      when(
        () => walletTransactions.getWalletTransactions(
          walletId: any(named: 'walletId'),
          sync: any(named: 'sync'),
          environment: any(named: 'environment'),
        ),
      ).thenAnswer((_) async => Ok([tx]));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(2));
      final walletRow = transactions.firstWhere(
        (t) => t.walletTransaction?.txId == 'sell-tx-2',
      );
      expect(walletRow.order, isNull);
    },
  );

  test(
    'degrades cleanly when reading payjoin external links fails',
    () async {
      final order = _buyOrder(orderId: 'buy-3');
      when(
        () => payjoinSessions.externalLinks(network: BitcoinNetwork.mainnet),
      ).thenAnswer((_) async => const Err(PayjoinStorageFailure('db busy')));
      when(
        () => ordersRepository.getOrders(),
      ).thenAnswer((_) async => Ok([order]));

      final transactions = _transactionsOf(await usecase.execute());

      expect(transactions, hasLength(1));
      expect(transactions.single.order, order);
    },
  );
}
