import 'dart:async';

import 'package:bull_ui/bull_ui.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:primitives/primitives.dart';
import 'package:satoshifier/payment_request.dart';
import 'package:secrets/secrets.dart' show WalletRegistration;
import 'package:url_launcher/url_launcher.dart';

import '../../generated/l10n/scan_anything_localizations.dart';
import '../domain/scan_anything_failure.dart';
import '../domain/scan_result.dart';
import '../domain/secret_detector.dart';
import '../presentation/scan_anything_cubit.dart';
import '../presentation/scan_anything_l10n.dart';
import '../scan_anything_feature.dart';

/// Field Manual bottom sheet presenting a classified [ScanResult] and its
/// safe actions.
final class ScanResultSheet extends StatelessWidget {
  final ScanResult result;
  final ScanActionHandlers actions;

  const ScanResultSheet({
    super.key,
    required this.result,
    required this.actions,
  });

  static Future<void> show(
    BuildContext context, {
    required ScanResult result,
    required ScanActionHandlers actions,
  }) {
    final cubit = context.read<ScanAnythingCubit>();
    return BullBottomSheet.show<void>(
      context: context,
      child: BlocProvider.value(
        value: cubit,
        child: ScanResultSheet(result: result, actions: actions),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    BullSnackBar.show(context, message: context.scanLoc.copied);
  }

  Future<void> _openExplorer(
    BuildContext context, {
    required Future<Result<Uri, ScanAnythingFailure>> Function() resolve,
  }) async {
    final outcome = await resolve();
    if (!context.mounted) return;
    switch (outcome) {
      case Ok(:final value):
        final customHandler = actions.openExplorerUrl;
        if (customHandler != null) {
          await customHandler(context, value);
        } else {
          final launched = await launchUrl(
            value,
            mode: LaunchMode.externalApplication,
          );
          if (!launched && context.mounted) {
            BullSnackBar.show(
              context,
              message: context.scanLoc.explorerOpenFailed,
            );
          }
        }
      case Err():
        BullSnackBar.show(context, message: context.scanLoc.explorerOpenFailed);
    }
  }

  void _closeAndRun(BuildContext context, VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final loc = context.scanLoc;
    final colors = context.bull;
    final selectedIndex = context.select(
      (ScanAnythingCubit c) => c.state.selectedSignerAccountIndex,
    );

    return BullSheetContent(
      title: _title(context, result),
      namesRoute: true,
      body: Padding(
        padding: const EdgeInsets.only(
          top: BullSpacing.xs,
          bottom: BullSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: BullSpacing.xs,
              runSpacing: BullSpacing.xs,
              children: _badges(context, result),
            ),
            const Gap(BullSpacing.sm),
            ..._bodyWidgets(context, result, selectedIndex),
          ],
        ),
      ),
      footer: _footer(context, result, selectedIndex, loc, colors),
    );
  }

  String _title(BuildContext context, ScanResult result) {
    final loc = context.scanLoc;
    return switch (result) {
      PaymentRequestScanResult(:final request) => switch (request) {
        BitcoinPaymentRequest() => loc.resultBitcoinAddress,
        LiquidPaymentRequest() => loc.resultLiquidAddress,
        Bolt11PaymentRequest() => loc.resultLightningInvoice,
        LnAddressPaymentRequest() => loc.resultLightningAddress,
        Bip21PaymentRequest(:final network) =>
          network is LiquidNetwork
              ? loc.resultLiquidPayment
              : loc.resultBitcoinPayment,
        PsbtPaymentRequest() => loc.resultPsbt,
      },
      ArkAddressScanResult() => loc.resultArkAddress,
      SilentPaymentScanResult() => loc.resultSilentPayment,
      TransactionIdScanResult() => loc.resultTransactionId,
      SignedTransactionScanResult(:final isPsbt) =>
        isPsbt ? loc.resultPsbt : loc.resultSignedTransaction,
      ElectrumServerScanResult() => loc.resultElectrumServer,
      WatchOnlyKeyScanResult() => loc.resultWatchOnlyKey,
      SignerExportScanResult() => loc.resultSignerExport,
      OwnWalletKeyScanResult() => loc.resultOwnWallet,
      WrongNetworkScanResult() => loc.resultWrongNetwork,
      SecretDetectedScanResult() => loc.resultSecretDetected,
      UnknownTextScanResult() => loc.resultUnknownText,
    };
  }

  List<Widget> _badges(BuildContext context, ScanResult result) {
    final loc = context.scanLoc;
    final colors = context.bull;

    Widget neutral(String label) => BullBadge(
      label: label,
      uppercase: true,
      background: colors.surface,
      foreground: colors.textSecondary,
      border: Border.all(color: colors.cardBorder),
    );

    Widget networkBadge(Network network) => neutral(switch (network.env) {
      NetworkEnv.mainnet => loc.badgeMainnet,
      NetworkEnv.testnet => loc.badgeTestnet,
      NetworkEnv.regtest => loc.badgeRegtest,
      NetworkEnv.signet => loc.badgeSignet,
    });

    return switch (result) {
      PaymentRequestScanResult(:final request, :final network) => [
        switch (request) {
          BitcoinPaymentRequest() => BullBadge(
            label: loc.badgeBitcoin,
            uppercase: true,
            background: colors.bitcoinOrange.withValues(alpha: 0.16),
            foreground: colors.bitcoinOrange,
          ),
          LiquidPaymentRequest() => BullBadge(
            label: loc.badgeLiquid,
            uppercase: true,
            background: colors.liquidTeal.withValues(alpha: 0.16),
            foreground: colors.liquidTeal,
          ),
          Bolt11PaymentRequest() => BullBadge(
            label: loc.badgeLightning,
            uppercase: true,
            background: colors.bitcoinOrange.withValues(alpha: 0.16),
            foreground: colors.bitcoinOrange,
          ),
          LnAddressPaymentRequest() => BullBadge(
            label: loc.badgeLightning,
            uppercase: true,
            background: colors.bitcoinOrange.withValues(alpha: 0.16),
            foreground: colors.bitcoinOrange,
          ),
          Bip21PaymentRequest(:final network) =>
            network is LiquidNetwork
                ? BullBadge(
                    label: loc.badgeLiquid,
                    uppercase: true,
                    background: colors.liquidTeal.withValues(alpha: 0.16),
                    foreground: colors.liquidTeal,
                  )
                : BullBadge(
                    label: loc.badgeBitcoin,
                    uppercase: true,
                    background: colors.bitcoinOrange.withValues(alpha: 0.16),
                    foreground: colors.bitcoinOrange,
                  ),
          PsbtPaymentRequest() => neutral(loc.badgePsbt),
        },
        if (request is Bip21PaymentRequest) neutral(loc.badgeBip21),
        if (request is Bolt11PaymentRequest) neutral(loc.badgeBolt11),
        if (request is LnAddressPaymentRequest) neutral(loc.badgeLnurl),
        if (network != null) networkBadge(network),
      ],
      ArkAddressScanResult(:final network, :final arkEnabled) => [
        BullBadge(
          label: loc.badgeArk,
          uppercase: true,
          background: colors.arkBlue,
          foreground: colors.onPrimary,
        ),
        networkBadge(network),
        if (!arkEnabled)
          BullBadge(
            label: loc.badgeDisabled,
            uppercase: true,
            background: colors.warningContainer,
            foreground: colors.warning,
          ),
      ],
      SilentPaymentScanResult(:final network) => [
        BullBadge(
          label: loc.badgeSilentPayments,
          uppercase: true,
          background: colors.torPurple.withValues(alpha: 0.16),
          foreground: colors.torPurple,
        ),
        networkBadge(network),
      ],
      TransactionIdScanResult(:final network) => [
        neutral(loc.badgeTxid),
        networkBadge(network),
      ],
      SignedTransactionScanResult(:final isPsbt) => [
        BullBadge(
          label: isPsbt ? loc.badgePsbt : loc.badgeRawHex,
          uppercase: true,
          background: colors.bitcoinOrange.withValues(alpha: 0.16),
          foreground: colors.bitcoinOrange,
        ),
      ],
      ElectrumServerScanResult(:final enableSsl) => [
        BullBadge(
          label: enableSsl ? loc.badgeSsl : loc.badgeTcp,
          uppercase: true,
          background: enableSsl ? colors.successContainer : colors.surface,
          foreground: enableSsl ? colors.success : colors.textSecondary,
        ),
      ],
      WatchOnlyKeyScanResult(:final input) => [
        neutral(loc.badgeWatchOnly),
        networkBadge(input.network),
      ],
      SignerExportScanResult(:final export) => [
        if (export.deviceName case final device?) neutral(device),
        BullBadge(
          label: loc.badgeAccountsCount(export.accounts.length),
          uppercase: true,
          background: colors.bitcoinOrange.withValues(alpha: 0.16),
          foreground: colors.bitcoinOrange,
        ),
      ],
      OwnWalletKeyScanResult(:final wallet) => [
        BullBadge(
          label: loc.badgeAlreadyImported,
          uppercase: true,
          background: colors.successContainer,
          foreground: colors.success,
        ),
        if (wallet.label case final label? when label.trim().isNotEmpty)
          neutral(label),
      ],
      WrongNetworkScanResult(:final scannedNetwork) => [
        BullBadge(
          label: _networkLabel(context, scannedNetwork),
          uppercase: true,
          background: colors.warningContainer,
          foreground: colors.warning,
        ),
      ],
      SecretDetectedScanResult() => [
        BullBadge(
          label: loc.badgeBlocked,
          uppercase: true,
          background: colors.errorContainer,
          foreground: colors.error,
        ),
      ],
      UnknownTextScanResult() => [neutral(loc.badgePlainText)],
    };
  }

  List<Widget> _bodyWidgets(
    BuildContext context,
    ScanResult result,
    int selectedIndex,
  ) {
    final loc = context.scanLoc;
    final colors = context.bull;

    return switch (result) {
      PaymentRequestScanResult(:final request, :final displayAddress) => [
        if (request.amountSat case final sats? when sats > 0) ...[
          _AmountCard(sats: sats),
          const Gap(BullSpacing.sm),
        ],
        _IdentifierTile(
          label: request is Bolt11PaymentRequest
              ? loc.fieldInvoice
              : loc.fieldDestination,
          value: displayAddress,
        ),
        if (request case Bip21PaymentRequest(:final label, :final message)
            when label.isNotEmpty || message.isNotEmpty) ...[
          const Gap(BullSpacing.sm),
          _MetaTable(
            rows: [
              if (label.isNotEmpty) (loc.metaLabel, label, false),
              if (message.isNotEmpty) (loc.metaMessage, message, false),
            ],
          ),
        ],
        if (request case Bolt11PaymentRequest(:final description)
            when description.isNotEmpty) ...[
          const Gap(BullSpacing.sm),
          _MetaTable(rows: [(loc.metaDescription, description, false)]),
        ],
      ],
      ArkAddressScanResult(:final address, :final arkEnabled) => [
        if (!arkEnabled) ...[
          BullNotice(
            tone: BullNoticeTone.warning,
            tinted: true,
            title: loc.noticeArkDisabledTitle,
            body: loc.noticeArkDisabledBody,
          ),
          const Gap(BullSpacing.sm),
        ],
        _IdentifierTile(label: loc.fieldArkAddress, value: address),
        if (arkEnabled) ...[
          const Gap(BullSpacing.sm),
          _MetaTable(
            rows: [
              (loc.metaProtocol, loc.metaProtocolArk, false),
              (loc.metaAccount, loc.metaArkEnabled, false),
            ],
          ),
        ],
      ],
      SilentPaymentScanResult(:final address, :final canPay) => [
        if (!canPay) ...[
          BullNotice(
            tone: BullNoticeTone.warning,
            tinted: true,
            title: loc.noticeSilentUnavailableTitle,
            body: loc.noticeSilentUnavailableBody,
          ),
          const Gap(BullSpacing.sm),
        ],
        _IdentifierTile(label: loc.fieldSilentAddress, value: address),
      ],
      TransactionIdScanResult(:final txid) => [
        _IdentifierTile(
          label: loc.fieldTxid,
          value: txid.length == 64
              ? '${txid.substring(0, 32)}\n${txid.substring(32)}'
              : txid,
        ),
      ],
      SignedTransactionScanResult(:final raw, :final byteLength) => [
        _IdentifierTile(label: loc.fieldPayload, value: _truncate(raw, 96)),
        const Gap(BullSpacing.sm),
        _MetaTable(rows: [(loc.metaSize, loc.metaSizeBytes(byteLength), true)]),
      ],
      ElectrumServerScanResult(:final raw, :final host, :final port) => [
        _IdentifierTile(label: loc.fieldEndpoint, value: raw),
        const Gap(BullSpacing.sm),
        _MetaTable(
          rows: [
            (loc.metaHost, host, true),
            (loc.metaPort, port.toString(), true),
          ],
        ),
      ],
      WatchOnlyKeyScanResult(:final input, :final label) => [
        _IdentifierTile(label: loc.fieldPublicKey, value: input.pubkey),
        const Gap(BullSpacing.sm),
        _MetaTable(rows: [(loc.metaAccount, label, false)]),
      ],
      SignerExportScanResult(:final export) => [
        for (var i = 0; i < export.accounts.length; i++) ...[
          if (i > 0) const Gap(BullSpacing.xs),
          BullBorderedTile(
            backgroundColor: i == selectedIndex
                ? colors.surface
                : colors.cardBackground,
            onTap: () =>
                context.read<ScanAnythingCubit>().selectSignerAccount(i),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BullText(
                        export.accounts[i].label,
                        style: context.bullType.label.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (export.accounts[i].derivationPath
                          case final path?) ...[
                        const Gap(BullSpacing.xxs),
                        BullText(
                          path,
                          style: context.bullType.identifierCompact,
                          color: colors.textMuted,
                        ),
                      ],
                    ],
                  ),
                ),
                BullBadge(
                  label: i == selectedIndex
                      ? loc.badgeSelected
                      : loc.badgeSelect,
                  uppercase: true,
                  background: i == selectedIndex
                      ? colors.primary
                      : colors.surface,
                  foreground: i == selectedIndex
                      ? colors.onPrimary
                      : colors.textSecondary,
                ),
              ],
            ),
          ),
        ],
      ],
      OwnWalletKeyScanResult(:final wallet, :final publicKey) => [
        BullNotice(
          tone: BullNoticeTone.success,
          tinted: true,
          title: loc.noticeOwnWalletTitle,
          body: loc.noticeOwnWalletBody(_walletDisplayName(wallet, loc)),
        ),
        const Gap(BullSpacing.sm),
        _IdentifierTile(label: loc.fieldPublicKey, value: publicKey),
      ],
      WrongNetworkScanResult(
        :final scannedNetwork,
        :final activeEnvironment,
        :final displayValue,
      ) =>
        [
          BullNotice(
            tone: BullNoticeTone.warning,
            tinted: true,
            title: loc.noticeWrongNetworkTitle(
              _networkLabel(context, scannedNetwork),
            ),
            body: loc.noticeWrongNetworkBody(
              _envLabel(context, activeEnvironment),
            ),
          ),
          const Gap(BullSpacing.sm),
          _IdentifierTile(label: loc.fieldDestination, value: displayValue),
        ],
      SecretDetectedScanResult(:final kind) => [
        BullNotice(
          tone: BullNoticeTone.error,
          tinted: true,
          title: kind == DetectedSecretKind.recoveryPhrase
              ? loc.noticeSecretMnemonicTitle
              : loc.noticeSecretPrivateKeyTitle,
          body: loc.noticeSecretBody,
        ),
      ],
      UnknownTextScanResult(:final raw) => [
        BullNotice(
          tone: BullNoticeTone.neutral,
          title: loc.noticeUnknownTitle,
          body: loc.noticeUnknownBody,
        ),
        const Gap(BullSpacing.sm),
        _IdentifierTile(
          label: loc.fieldScannedContent,
          value: _truncate(raw, 240),
        ),
      ],
    };
  }

  Widget _footer(
    BuildContext context,
    ScanResult result,
    int selectedIndex,
    ScanAnythingLocalizations loc,
    BullTheme colors,
  ) {
    final cubit = context.read<ScanAnythingCubit>();

    return switch (result) {
      PaymentRequestScanResult(
        :final raw,
        :final request,
        :final network,
        :final canSwap,
        :final displayAddress,
        :final isExplorerAddress,
      ) =>
        BullActionStack(
          primary: BullStackAction(
            label: request is Bolt11PaymentRequest
                ? loc.actionPayInvoice
                : loc.actionPay,
            onPressed: () =>
                _closeAndRun(context, () => actions.openSend(context, raw)),
          ),
          secondary: [
            if (canSwap && network != null)
              BullStackAction(
                label: loc.actionTransferToAddress,
                onPressed: () => _closeAndRun(
                  context,
                  () => actions.openSwap(
                    context,
                    address: displayAddress,
                    network: network,
                  ),
                ),
              ),
            if (isExplorerAddress && network != null)
              BullStackAction(
                label: loc.actionOpenExplorer,
                onPressed: () => _openExplorer(
                  context,
                  resolve: () => cubit.addressExplorerUrl(
                    displayAddress,
                    network: network,
                  ),
                ),
              ),
            BullStackAction(
              label: request is Bolt11PaymentRequest
                  ? loc.copyInvoice
                  : loc.copyAddress,
              onPressed: () => _copy(context, displayAddress),
            ),
          ],
        ),
      ArkAddressScanResult(:final address, :final arkEnabled) =>
        arkEnabled
            ? BullActionStack(
                primary: BullStackAction(
                  label: loc.actionSendArk,
                  onPressed: () => _closeAndRun(
                    context,
                    () => actions.openSend(context, address),
                  ),
                ),
                secondary: [
                  BullStackAction(
                    label: loc.copyAddress,
                    onPressed: () => _copy(context, address),
                  ),
                ],
              )
            : BullActionStack(
                primary: BullStackAction(
                  label: loc.copyAddress,
                  onPressed: () => _copy(context, address),
                ),
                secondary: [
                  BullStackAction(
                    label: loc.scanAgain,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
      SilentPaymentScanResult(:final address, :final canPay) =>
        canPay
            ? BullActionStack(
                primary: BullStackAction(
                  label: loc.actionPay,
                  onPressed: () => _closeAndRun(
                    context,
                    () => actions.openSilentSend(context, address),
                  ),
                ),
                secondary: [
                  BullStackAction(
                    label: loc.copyAddress,
                    onPressed: () => _copy(context, address),
                  ),
                ],
              )
            : BullActionStack(
                primary: BullStackAction(
                  label: loc.copyAddress,
                  onPressed: () => _copy(context, address),
                ),
                secondary: [
                  BullStackAction(
                    label: loc.scanAgain,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
      TransactionIdScanResult(:final txid, :final network) => BullActionStack(
        primary: BullStackAction(
          label: loc.actionOpenExplorer,
          onPressed: () => _openExplorer(
            context,
            resolve: () => cubit.transactionExplorerUrl(txid, network: network),
          ),
        ),
        secondary: [
          BullStackAction(
            label: loc.copyTxid,
            onPressed: () => _copy(context, txid),
          ),
        ],
      ),
      SignedTransactionScanResult(:final raw) => BullActionStack(
        primary: BullStackAction(
          label: loc.actionReviewBroadcast,
          onPressed: () => _closeAndRun(
            context,
            () => actions.openSignedTransaction(context, raw),
          ),
        ),
        secondary: [
          BullStackAction(
            label: loc.copyRawHex,
            onPressed: () => _copy(context, raw),
          ),
        ],
      ),
      ElectrumServerScanResult(:final raw, :final cleanUrl, :final enableSsl) =>
        BullActionStack(
          primary: BullStackAction(
            label: loc.actionAddElectrum,
            onPressed: () => _closeAndRun(
              context,
              () => actions.openAddElectrumServer(
                context,
                url: cleanUrl,
                enableSsl: enableSsl,
              ),
            ),
          ),
          secondary: [
            BullStackAction(
              label: loc.copyServer,
              onPressed: () => _copy(context, raw),
            ),
          ],
        ),
      WatchOnlyKeyScanResult(:final input, :final raw) => BullActionStack(
        primary: BullStackAction(
          label: loc.actionImportWatchOnly,
          onPressed: () => _closeAndRun(
            context,
            () => actions.openWatchOnlyImport(context, input),
          ),
        ),
        secondary: [
          BullStackAction(
            label: loc.copyKey,
            onPressed: () => _copy(context, raw),
          ),
        ],
      ),
      SignerExportScanResult(:final export, :final raw) => BullActionStack(
        primary: BullStackAction(
          label: loc.actionImportSelectedAccount,
          onPressed: () {
            final safeIndex = selectedIndex.clamp(
              0,
              export.accounts.length - 1,
            );
            final chosen = export.accounts[safeIndex].input;
            _closeAndRun(
              context,
              () => actions.openWatchOnlyImport(context, chosen),
            );
          },
        ),
        secondary: [
          BullStackAction(
            label: loc.copyExport,
            onPressed: () => _copy(context, raw),
          ),
        ],
      ),
      OwnWalletKeyScanResult(:final wallet, :final publicKey) =>
        BullActionStack(
          primary: BullStackAction(
            label: loc.actionOpenWallet(_walletDisplayName(wallet, loc)),
            onPressed: () => _closeAndRun(
              context,
              () => actions.openWallet(context, wallet),
            ),
          ),
          secondary: [
            BullStackAction(
              label: loc.copyKey,
              onPressed: () => _copy(context, publicKey),
            ),
          ],
        ),
      WrongNetworkScanResult(:final displayValue) => BullActionStack(
        primary: BullStackAction(
          label: loc.scanAgain,
          onPressed: () => Navigator.of(context).pop(),
        ),
        secondary: [
          BullStackAction(
            label: loc.copy,
            onPressed: () => _copy(context, displayValue),
          ),
        ],
      ),
      SecretDetectedScanResult() => BullActionStack(
        primary: BullStackAction(
          label: loc.scanAgain,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      UnknownTextScanResult(:final raw) => BullActionStack(
        primary: BullStackAction(
          label: loc.copyText,
          onPressed: () => _copy(context, raw),
        ),
        secondary: [
          BullStackAction(
            label: loc.scanAgain,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    };
  }

  static String _walletDisplayName(
    WalletRegistration wallet,
    ScanAnythingLocalizations loc,
  ) => switch (wallet.label?.trim()) {
    final String name when name.isNotEmpty => name,
    _ => loc.defaultWalletName,
  };

  static String _truncate(String value, int maxLength) =>
      value.length <= maxLength ? value : '${value.substring(0, maxLength)}…';

  static String _networkLabel(BuildContext context, Network network) =>
      _envLabel(context, network.env);

  static String _envLabel(BuildContext context, NetworkEnv env) {
    final loc = context.scanLoc;
    return switch (env) {
      NetworkEnv.mainnet => loc.badgeMainnet,
      NetworkEnv.testnet => loc.badgeTestnet,
      NetworkEnv.regtest => loc.badgeRegtest,
      NetworkEnv.signet => loc.badgeSignet,
    };
  }
}

final class _AmountCard extends StatelessWidget {
  final int sats;

  const _AmountCard({required this.sats});

  @override
  Widget build(BuildContext context) {
    final colors = context.bull;
    final btc = ConvertAmount.satsToBtc(sats);
    return BullBorderedTile(
      backgroundColor: colors.cardBackground,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          BullText(
            btc.toStringAsFixed(8),
            style: context.bullType.headline,
            color: colors.text,
          ),
          const Gap(BullSpacing.xs),
          BullText(
            'BTC',
            style: context.bullType.label,
            color: colors.textMuted,
          ),
        ],
      ),
    );
  }
}

final class _IdentifierTile extends StatelessWidget {
  final String label;
  final String value;

  const _IdentifierTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final colors = context.bull;
    return BullBorderedTile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BullText(
            label.toUpperCase(),
            style: context.bullType.sectionLabel,
            color: colors.textMuted,
          ),
          const Gap(BullSpacing.xs),
          SelectableText(
            value,
            style: context.bullType.identifierCompact.copyWith(
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}

final class _MetaTable extends StatelessWidget {
  final List<(String, String, bool)> rows;

  const _MetaTable({required this.rows});

  @override
  Widget build(BuildContext context) {
    final colors = context.bull;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.cardBorder)),
      ),
      child: Column(
        children: [
          for (final (key, value, mono) in rows)
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: colors.cardBorder)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: BullSpacing.xs),
                child: Row(
                  children: [
                    BullText(
                      key,
                      style: context.bullType.caption,
                      color: colors.textMuted,
                    ),
                    const Gap(BullSpacing.sm),
                    Expanded(
                      child: BullText(
                        value,
                        textAlign: TextAlign.end,
                        style: mono
                            ? context.bullType.identifierCompact
                            : context.bullType.label,
                        color: colors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
