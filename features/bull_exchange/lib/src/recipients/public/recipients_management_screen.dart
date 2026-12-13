import 'package:bull_exchange/src/recipients/public/recipient_filter_criteria.dart';
import 'package:bull_exchange/src/recipients/ui/screens/recipients_screen.dart';
import 'package:exchange/exchange.dart';
import 'package:flutter/widgets.dart';

/// Standalone recipients management screen opened from Exchange Settings:
/// lists all recipients across all payout rails and lets the user add new
/// recipients, returning to the refreshed list after saving.
class RecipientsManagementScreen extends StatelessWidget {
  const RecipientsManagementScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return RecipientsScreen.manage(
      filter: RecipientFilterCriteria(
        types: [for (final rail in PayoutRails.all) rail.type],
      ),
      onBack: onBack,
    );
  }
}
