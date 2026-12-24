import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../subscriptions_screen.dart';
import 'web_kit.dart';

class WebSubscriptions extends StatelessWidget {
  const WebSubscriptions({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.select<KaasiStore, int>((s) => s.subscriptions.where((x) => !x.recurring).length);
    return WebPage(
      title: 'Subscriptions',
      subtitle: n == 0 ? 'What renews, when, and what it costs' : '$n ${n == 1 ? 'subscription' : 'subscriptions'}',
      actions: [WebButton(label: 'Add subscription', icon: 'add', onTap: () => openSubscriptionEditor(context))],
      child: n == 0
          ? WebCard(
              child: Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: const SubsEmpty()),
              ),
            )
          : WebSplit(main: const SubscriptionsBody(), side: const _AllSubs()),
    );
  }
}

/// Every subscription, the next to be paid first.
class _AllSubs extends StatelessWidget {
  const _AllSubs();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final far = DateTime(9999);
    final subs = [...store.subscriptions.where((x) => !x.recurring)]..sort((a, b) => (a.nextPayment(today) ?? far).compareTo(b.nextPayment(today) ?? far));
    return WebCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CardTitle('All subscriptions'),
          const SizedBox(height: 8),
          for (final x in subs) SubRow(sub: x),
        ],
      ),
    );
  }
}
