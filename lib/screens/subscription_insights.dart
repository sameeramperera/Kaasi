import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/subscription.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'subscription_payment_sheet.dart';
import '../widgets/layout.dart';
import 'subscriptions_screen.dart';

/// A page on the phone, a dialog on a wide screen.
Future<void> openSubscriptionInsights(BuildContext context, Subscription sub) {
  final page = SubscriptionInsights(id: sub.id);
  if (isDesktop(context)) return showKaasiSheet<void>(context, (_) => page);
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [page]),
        ),
      ),
    ),
  );
}

/// What one subscription has cost, month by month, and what is next.
class SubscriptionInsights extends StatelessWidget {
  const SubscriptionInsights({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final sub = store.subscriptions.where((x) => x.id == id).firstOrNull;
    if (sub == null) {
      return Row(
        children: [
          if (!isDesktop(context)) ...[
            RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
            const SizedBox(width: 12),
          ],
          Expanded(child: Text('This subscription was deleted.', style: ts(15, 600, c.muted))),
        ],
      );
    }
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);

    final past = store.subscriptionPastPayments(sub, today);
    final next = store.subscriptionNextDue(sub, today);
    final payDay = PayButton.dayFor(store, sub, today);
    final months = (today.year - sub.start.year) * 12 + today.month - sub.start.month + (today.day >= sub.start.day ? 0 : -1);
    final since = switch (months) {
      < 1 => 'under a month',
      < 12 => '$months ${months == 1 ? 'month' : 'months'}',
      12 => '1 year',
      _ => '${(months / 12).toStringAsFixed(months % 12 == 0 ? 0 : 1)} years',
    };

    final cat = store.category(sub.categoryId);
    final acct = store.accounts.where((a) => a.id == sub.accountId).firstOrNull;

    Widget stat(String label, String value, {String? note, Color? color}) => Expanded(
      child: KaasiCard(
        padding: const EdgeInsets.all(14),
        radius: 20,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: ts(12, 600, c.muted)),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, maxLines: 1, style: ts(19, 800, color ?? c.text, spacing: -0.4)),
            ),
            if (note != null) ...[const SizedBox(height: 2), Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, 600, c.muted))],
          ],
        ),
      ),
    );
    Widget detail(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Text(k, style: ts(14, 600, c.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(v, textAlign: TextAlign.right, style: ts(14, 700, c.text)),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (!isDesktop(context)) ...[
              RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
            ],
            const Spacer(),
            RoundIconButton(
              icon: ms('edit'),
              label: 'Edit subscription',
              onTap: () => openSubscriptionEditor(context, sub: sub),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            SubIcon(sub, size: 60),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [Text(sub.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(24, 800, c.text, spacing: -0.5))],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            stat(
              'Next payment',
              next == null ? 'Ended' : DateFormat('d MMM').format(next),
              note: next == null ? null : dueLabel(next),
              color: next != null && next.difference(today).inDays <= 2 ? c.warn : null,
            ),
            const SizedBox(width: 10),
            stat('Per month', amt(sub.monthlyCost), note: sub.cycle == BillingCycle.monthly ? 'Billed monthly' : 'On average'),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            stat('Paid so far', amt(past.length * sub.price), note: '${past.length} ${past.length == 1 ? 'payment' : 'payments'} in $since'),
            const SizedBox(width: 10),
            stat('Subscribed', since[0].toUpperCase() + since.substring(1), note: 'Since ${DateFormat('MMM yyyy').format(sub.start)}'),
          ],
        ),
        if (payDay != null) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: PayButton(sub: sub, day: payDay),
          ),
        ],
        if (past.isNotEmpty) ...[
          const SizedBox(height: 16),
          const SectionLabel('Payments'),
          const SizedBox(height: 8),
          KaasiCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (final d in past.reversed.take(12))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        Expanded(child: Text(DateFormat('EEE d MMM yyyy').format(d), style: ts(14, 600, c.text))),
                        Flexible(
                          flex: 3,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (store.subscriptionPaid(sub, d))
                                  Text('Paid', style: ts(12, 800, c.pos))
                                else if (store.subscriptionSkipped(sub, d))
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => store.unskipSubscription(sub, d),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      child: Text('Skipped · Undo', style: ts(12, 700, c.muted)),
                                    ),
                                  )
                                else ...[
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => store.skipSubscription(sub, d),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      child: Text('Skip', style: ts(12, 700, c.muted)),
                                    ),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => markSubscriptionPaid(context, sub, d),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                      child: Text('Mark paid', style: ts(12, 700, c.link)),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 12),
                                Text(amt(sub.price), style: ts(14, 800, c.text)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        const SectionLabel('Details'),
        const SizedBox(height: 8),
        KaasiCard(
          radius: 24,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              detail('Billing', sub.cycle.label),
              detail('Started', DateFormat('d MMM yyyy').format(sub.start)),
              if (sub.trialEnd != null) detail('Free trial until', DateFormat('d MMM yyyy').format(sub.trialEnd!)),
              if (sub.end != null) detail('Ends', DateFormat('d MMM yyyy').format(sub.end!)),
              detail('Category', cat == null ? 'Not set' : (cat.parentId == null ? cat.name : '${store.category(cat.parentId)?.name ?? ''} · ${cat.name}')),
              detail('Paid from', acct?.name ?? 'Not set'),
              if (sub.note.isNotEmpty) detail('Note', sub.note),
            ],
          ),
        ),
      ],
    );
  }
}
