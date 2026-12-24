import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../subscriptions_screen.dart';
import 'web_kit.dart';

/// Bills: rent, insurance and the like, kept apart from subscriptions.
class WebBills extends StatelessWidget {
  const WebBills({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.select<KaasiStore, int>((s) => s.subscriptions.where((x) => x.recurring).length);
    return WebPage(
      title: 'Bills',
      subtitle: n == 0 ? 'Rent, insurance, electricity' : '$n ${n == 1 ? 'bill' : 'bills'}',
      actions: [WebButton(label: 'Add bill', icon: 'add', onTap: () => openRecurringEditor(context))],
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 720), child: RecurringBody()),
      ),
    );
  }
}
