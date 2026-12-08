import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kasi_store.dart';
import '../subscriptions_screen.dart';
import 'web_kit.dart';

class WebSubscriptions extends StatelessWidget {
  const WebSubscriptions({super.key});

  @override
  Widget build(BuildContext context) {
    final n = context.select<KasiStore, int>((s) => s.subscriptions.length);
    return WebPage(
      title: 'Subscriptions',
      subtitle: n == 0 ? 'What renews, when, and what it costs' : '$n ${n == 1 ? 'subscription' : 'subscriptions'}',
      actions: [WebButton(label: 'Add subscription', icon: 'add', onTap: () => openSubscriptionEditor(context))],
      // The phone layout, kept to a readable width.
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: const SubscriptionsBody()),
      ),
    );
  }
}
