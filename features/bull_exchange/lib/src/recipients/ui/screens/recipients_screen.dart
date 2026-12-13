import 'package:bull_exchange/src/exchange_l10n.dart';
import 'package:bull_exchange/src/recipients/ui/widgets/new_recipient_tab.dart';
import 'package:bull_exchange/src/recipients/ui/widgets/recipients_list_tab.dart';
import 'package:bull_exchange/src/recipients/domain/recipients_event.dart';
import 'package:bull_exchange/src/recipients/domain/recipients_state.dart';
import 'package:bull_exchange/src/recipients/presentation/recipients_bloc.dart';
import 'package:bull_exchange/src/recipients/public/recipient_filter_criteria.dart';
import 'package:bull_exchange/src/recipients/ui/widgets/confidential_sepa_availability_status.dart';
import 'package:bull_exchange/src/recipients/recipients_scope.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:bull_ui/bull_ui.dart';
import 'package:exchange/exchange.dart';
import 'package:bull_exchange/src/presentation/exchange_failure_l10n.dart';

enum RecipientsTab { newRecipient, recipientsList }

enum RecipientsScreenMode { pick, manage }

class RecipientsScreen extends StatelessWidget {
  const RecipientsScreen({
    required this.filter,
    required RecipientSelected this.onRecipientSelected,
    required this.onBack,
    this.fixedRecipientType,
    this.enforceRecipientFilter = false,
    this.isHookRunning,
    this.onRecipientAddedHookError,
    this.onRecipientSelectedHookError,
    super.key,
  }) : mode = RecipientsScreenMode.pick;

  const RecipientsScreen.manage({
    required this.filter,
    required this.onBack,
    super.key,
  }) : mode = RecipientsScreenMode.manage,
       onRecipientSelected = null,
       fixedRecipientType = null,
       enforceRecipientFilter = false,
       isHookRunning = null,
       onRecipientAddedHookError = null,
       onRecipientSelectedHookError = null;

  final RecipientsScreenMode mode;
  final RecipientFilterCriteria filter;
  final RecipientSelected? onRecipientSelected;

  /// The back of the screen's host (a flow's back event); never implied by
  /// the navigator, which can't pop the first page of a flow.
  final VoidCallback onBack;
  final RecipientType? fixedRecipientType;
  final bool enforceRecipientFilter;
  final bool? isHookRunning;
  final String? onRecipientAddedHookError;
  final String? onRecipientSelectedHookError;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<RecipientsBloc>(
      create: (context) =>
          RecipientsScope.read(context)
              .createRecipientsBloc(filter, onRecipientSelected)
            ..add(const RecipientsEvent.started()),
      child: _RecipientsScreenContent(
        mode: mode,
        onBack: onBack,
        fixedRecipientType: fixedRecipientType,
        enforceRecipientFilter: enforceRecipientFilter,
        isHookRunning: isHookRunning,
        onRecipientAddedHookError: onRecipientAddedHookError,
        onRecipientSelectedHookError: onRecipientSelectedHookError,
      ),
    );
  }
}

class _RecipientsScreenContent extends StatefulWidget {
  const _RecipientsScreenContent({
    required this.mode,
    required this.onBack,
    this.fixedRecipientType,
    this.enforceRecipientFilter = false,
    this.isHookRunning,
    this.onRecipientAddedHookError,
    this.onRecipientSelectedHookError,
  });
  final RecipientsScreenMode mode;
  final VoidCallback onBack;
  final RecipientType? fixedRecipientType;
  final bool enforceRecipientFilter;
  final bool? isHookRunning;
  final String? onRecipientAddedHookError;
  final String? onRecipientSelectedHookError;

  @override
  State<_RecipientsScreenContent> createState() =>
      _RecipientsScreenContentState();
}

class _RecipientsScreenContentState extends State<_RecipientsScreenContent> {
  RecipientsTab _currentTab = RecipientsTab.recipientsList;

  bool get _isManage => widget.mode == RecipientsScreenMode.manage;

  @override
  Widget build(BuildContext context) {
    return BlocListener<RecipientsBloc, RecipientsState>(
      listenWhen: (previous, current) =>
          _isManage &&
          previous.save is SaveSelecting &&
          current.save is SaveIdle,
      listener: (context, _) {
        setState(() => _currentTab = RecipientsTab.recipientsList);
        context.read<RecipientsBloc>().add(const RecipientsEvent.refreshed());
      },
      child: BullScaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Column(
              crossAxisAlignment: .stretch,
              children: [
                BullTopBar(
                  title: _isManage
                      ? context.loc.exchangeSettingsRecipientsTitle
                      : context.loc.recipientsScreenTitle,
                  onBack: widget.onBack,
                ),
                BlocSelector<RecipientsBloc, RecipientsState, bool>(
                  selector: (state) =>
                      state.isLoading || (widget.isHookRunning ?? false),
                  builder: (context, isLoading) =>
                      BullFadingLinearProgress(trigger: isLoading),
                ),
                const Gap(16.0),
                if (!_isManage && widget.fixedRecipientType == null) ...[
                  Text(
                    context.loc.recipientsScreenSubtitle,
                    style: context.bullType.caption.copyWith(
                      color: context.bull.secondary,
                    ),
                  ),
                  const Gap(16),
                ],
                BullSegmented(
                  items: {for (final tab in RecipientsTab.values) tab.name},
                  labelBuilder: (value) => switch (RecipientsTab.values.byName(
                    value,
                  )) {
                    RecipientsTab.newRecipient => context.loc.recipientsTabNew,
                    RecipientsTab.recipientsList =>
                      context.loc.recipientsTabList,
                  },
                  initialValue: _currentTab.name,
                  height: BullSpacing.xxl,
                  fitLabels: true,
                  onSelected: (value) => setState(() {
                    _currentTab = RecipientsTab.values.byName(value);
                  }),
                ),
                const Gap(16.0),
                BlocBuilder<RecipientsBloc, RecipientsState>(
                  buildWhen: (previous, current) =>
                      previous.failedToLoadConfidentialSepaAvailability !=
                      current.failedToLoadConfidentialSepaAvailability,
                  builder: (context, state) => ConfidentialSepaAvailabilityStatus(
                    failure: state.failedToLoadConfidentialSepaAvailability,
                    onRetry: () => context.read<RecipientsBloc>().add(
                      const RecipientsEvent.confidentialSepaAvailabilityRetried(),
                    ),
                  ),
                ),
                BlocBuilder<RecipientsBloc, RecipientsState>(
                  builder: (context, state) {
                    final type = widget.fixedRecipientType;
                    if (type == null ||
                        state.isLoading ||
                        state.failedToLoadConfidentialSepaAvailability !=
                            null ||
                        state.selectableRecipientTypes.contains(type)) {
                      return const SizedBox.shrink();
                    }
                    return Text(
                      const ExchangeVirtualIbanNotAvailableFailure()
                          .toTranslated(context),
                      style: context.bullType.body,
                    );
                  },
                ),
                Expanded(
                  child: switch (_currentTab) {
                    RecipientsTab.newRecipient => NewRecipientTab(
                      fixedRecipientType: widget.fixedRecipientType,
                      hookError: widget.onRecipientAddedHookError,
                    ),
                    RecipientsTab.recipientsList => RecipientsListTab(
                      enforceRecipientFilter: widget.enforceRecipientFilter,
                      showFilters: widget.fixedRecipientType == null,
                      selectable: !_isManage,
                      isHookRunning: widget.isHookRunning ?? false,
                      hookError: widget.onRecipientSelectedHookError,
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
