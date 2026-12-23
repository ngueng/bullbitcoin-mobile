# Scan Anything

One scanner for any QR code, NFC tag, or pasted/entered text. Identifies what the text is and offers safe wallet actions: pay, send via Ark, transfer to address, open in explorer, review and broadcast, import as watch-only, add an Electrum server, open an existing wallet, or copy.

Recovery phrases and private keys are recognized only to warn — raw secret text is never shown, logged, copied, or offered for import. Payloads for a different network than the app's active environment show a warning and no spend/import actions.

## Dependencies

Each format is parsed by its owning workspace member:
- `address_view`: payment request detection across networks (`PaymentDestinations.detectOnAnyNetwork`).
- `ark`: Ark address validation (`isArkAddress`); live availability is injected from the shell so this feature has no dependency on `bull_ark`.
- `silent`: Silent Payment address validation without requiring an active SP wallet.
- `wallet_import`: watch-only keys, descriptors, and hardware signer JSON exports (`WatchOnlyExport`).
- `electrum`: explicit Electrum server URI parsing (`ElectrumServerUrl.tryParseScanned`).
- `secrets`: public-key lookup against existing wallets (`WalletInventory.findWalletByPublicKey`).
- `scanning`: camera QR, NFC sheet, and hardware availability (`ScanningCapabilities`).
- `mempool`: explorer URLs on the user's configured server.

Navigation actions (Send, Transfer, Signed Transaction Reader, Watch-Only Import, Electrum Settings, Wallet Detail) are injected via `ScanActionHandlers` from the composition root to keep the feature dependency graph acyclic.
