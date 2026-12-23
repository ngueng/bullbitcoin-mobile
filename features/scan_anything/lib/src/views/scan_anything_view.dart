import 'dart:async';

import 'package:bull_ui/bull_ui.dart';
import 'package:bull_ui/pages.dart' show NfcSessionPrompt;
import 'package:flutter/services.dart' show Clipboard;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scanning/scanning.dart';

import '../domain/scan_result.dart';
import '../presentation/scan_anything_cubit.dart';
import '../presentation/scan_anything_l10n.dart';
import '../presentation/scan_anything_state.dart';
import '../scan_anything_feature.dart';
import '../widgets/scan_result_sheet.dart';

/// Main view for Scan Anything: full-bleed QR viewfinder when camera is
/// available, or Field Manual text/clipboard input surface when camera is
/// unavailable or manual entry is chosen.
final class ScanAnythingView extends StatefulWidget {
  final ScanActionHandlers actions;

  const ScanAnythingView({super.key, required this.actions});

  @override
  State<ScanAnythingView> createState() => _ScanAnythingViewState();
}

class _ScanAnythingViewState extends State<ScanAnythingView> {
  final _manualController = TextEditingController();
  String _manualText = '';
  bool _sheetOpen = false;

  @override
  void dispose() {
    _manualController.dispose();
    super.dispose();
  }

  Future<void> _handleInput(String raw) async {
    if (_sheetOpen || !mounted) return;
    final cubit = context.read<ScanAnythingCubit>();
    final result = await cubit.classify(raw);
    if (result == null || !mounted) return;
    if (result is SecretDetectedScanResult && _manualText.isNotEmpty) {
      setState(() {
        _manualText = '';
        _manualController.clear();
      });
    }
    _sheetOpen = true;
    try {
      await ScanResultSheet.show(
        context,
        result: result,
        actions: widget.actions,
      );
    } finally {
      _sheetOpen = false;
      if (mounted) cubit.clearResult();
    }
  }

  Future<void> _pasteAndClassify() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      BullSnackBar.show(context, message: context.scanLoc.clipboardEmpty);
      return;
    }
    await _handleInput(text);
  }

  Future<void> _pasteIntoManualField() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      BullSnackBar.show(context, message: context.scanLoc.clipboardEmpty);
      return;
    }
    setState(() {
      _manualText = text;
      _manualController.text = text;
    });
  }

  Future<void> _openNfc() async {
    if (!mounted) return;
    await NfcBottomSheet.showReadNfc(
      context: context,
      prompt: NfcSessionPrompt.custom(context.scanLoc.nfcPrompt),
      onDataReceived: (payload) async {
        if (!mounted) return;
        await _handleInput(payload);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ScanAnythingCubit>().state;
    return state.cameraAvailable && !state.manualEntry
        ? _buildCameraScanner(context, state)
        : _buildManualFallback(context, state);
  }

  Widget _buildCameraScanner(BuildContext context, ScanAnythingState state) {
    final loc = context.scanLoc;
    final colors = context.bull;
    return BullScaffold(
      backgroundColor: colors.onSurfaceFixed,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                QrScannerWidget(
                  onScanned: (data) => unawaited(_handleInput(data)),
                ),
                SafeArea(
                  bottom: false,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BullSpacing.sm,
                        vertical: BullSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          SizedBox.square(
                            dimension: BullSizes.touchTarget,
                            child: IconButton(
                              tooltip: MaterialLocalizations.of(context)
                                  .closeButtonTooltip,
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: BullGlyph(
                                BullGlyphShape.close,
                                color: colors.onPrimaryFixed,
                              ),
                            ),
                          ),
                          Expanded(
                            child: BullText(
                              loc.title.toUpperCase(),
                              textAlign: TextAlign.center,
                              style: context.bullType.headline,
                              color: colors.onPrimaryFixed,
                            ),
                          ),
                          const SizedBox(width: BullSizes.touchTarget),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.onSurfaceFixed,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  BullSpacing.page,
                  BullSpacing.sm,
                  BullSpacing.page,
                  BullSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BullText(
                      loc.viewfinderHint,
                      textAlign: TextAlign.center,
                      style: context.bullType.caption,
                      color: colors.onPrimaryFixed,
                    ),
                    const Gap(BullSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: BullButton.onDark(
                            label: loc.paste,
                            uppercase: true,
                            onPressed: _pasteAndClassify,
                          ),
                        ),
                        if (state.nfcAvailable) ...[
                          const Gap(BullSpacing.xs),
                          Expanded(
                            child: BullButton.onDark(
                              label: loc.readNfc,
                              uppercase: true,
                              onPressed: _openNfc,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const Gap(BullSpacing.xs),
                    BullButton.onDark(
                      label: loc.enterTextManually,
                      onPressed: () => context
                          .read<ScanAnythingCubit>()
                          .toggleManualEntry(true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildManualFallback(BuildContext context, ScanAnythingState state) {
    final loc = context.scanLoc;
    final colors = context.bull;
    return BullScaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BullTopBar(
              title: loc.title,
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(BullSpacing.page),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!state.cameraAvailable) ...[
                      BullNotice(
                        tone: BullNoticeTone.neutral,
                        title: loc.noCameraTitle,
                        body: loc.noCameraBody,
                      ),
                      const Gap(BullSpacing.md),
                    ],
                    BullText(
                      loc.manualInputLabel.toUpperCase(),
                      style: context.bullType.sectionLabel,
                      color: colors.textMuted,
                    ),
                    const Gap(BullSpacing.xs),
                    BullInputText(
                      uiKey: const Key('scan_anything_manual_input'),
                      controller: _manualController,
                      value: _manualText,
                      hint: loc.manualInputHint,
                      minLines: 3,
                      maxLines: 6,
                      autocorrect: false,
                      enableSuggestions: false,
                      style: context.bullType.identifierCompact,
                      onChanged: (value) => setState(() => _manualText = value),
                      onDone: (value) => unawaited(_handleInput(value)),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                BullSpacing.page,
                BullSpacing.sm,
                BullSpacing.page,
                BullSpacing.md,
              ),
              child: BullActionStack(
                primary: BullStackAction(
                  label: loc.identifyText,
                  onPressed: _manualText.trim().isEmpty || state.classifying
                      ? null
                      : () => unawaited(_handleInput(_manualText)),
                ),
                secondary: [
                  BullStackAction(
                    label: loc.pasteFromClipboard,
                    onPressed: _pasteIntoManualField,
                  ),
                  if (state.nfcAvailable)
                    BullStackAction(label: loc.readNfc, onPressed: _openNfc),
                  if (state.cameraAvailable)
                    BullStackAction(
                      label: loc.useCamera,
                      onPressed: () => context
                          .read<ScanAnythingCubit>()
                          .toggleManualEntry(false),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
