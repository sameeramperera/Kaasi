import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kasi_store.dart';
import '../../data/models.dart';
import '../../theme/kasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import '../../widgets/spending_tiles.dart';
import '../../widgets/morning_check.dart';
import 'web_accounts.dart' show showWebFixBalance;
import 'web_kit.dart';

class WebOverview extends StatelessWidget {
  const WebOverview({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final nav = WebNav.of(context);
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final hidden = store.hideAmounts;
    final inn = store.incomeIn(month), out = store.spentIn(month);
    int count(EntryKind k) => store.entries.where((e) => e.kind == k && e.date.year == now.year && e.date.month == now.month).length;
    String entries(int n) => '$n ${n == 1 ? 'entry' : 'entries'}';
    String amt(double v, {String sign = ''}) => hidden ? '••••' : '$sign${store.money(v, cents: false)}';
    final saved = inn - out;
    final recent = [...store.entries]..sort((a, b) => b.date.compareTo(a.date));
    final review = store.detections.length;

    return WebPage(
      title: 'Overview',
      subtitle: DateFormat('EEEE, d MMMM').format(now),
      actions: [if (review > 0) WebButton(label: '$review to review', icon: 'inbox', onTap: () => nav.go(WebTab.review))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (store.needsMorningCheck) ...[
            WebCard(
              child: MorningCheck(
                onFix: (a) => showWebFixBalance(context, a),
                button: (label, onTap) => Align(
                  alignment: Alignment.centerRight,
                  child: WebButton(label: label, primary: true, onTap: onTap),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          LayoutBuilder(
            builder: (_, box) {
              final stats = [
                StatCard(
                  label: 'In this month',
                  value: amt(inn, sign: '+'),
                  note: entries(count(EntryKind.income)),
                  color: c.pos,
                ),
                StatCard(
                  label: 'Out this month',
                  value: amt(out, sign: '−'),
                  note: entries(count(EntryKind.expense)),
                ),
                StatCard(
                  label: 'Saved this month',
                  value: amt(saved.abs(), sign: saved < 0 ? '−' : ''),
                  note: inn > 0 ? '${(saved / inn * 100).round()}% of income' : 'No income yet',
                ),
              ];
              if (box.maxWidth < 980) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Hero(),
                    const SizedBox(height: 16),
                    WebGrid(minWidth: 200, children: stats),
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Expanded(flex: 2, child: _Hero()),
                    for (final s in stats) ...[const SizedBox(width: 16), Expanded(child: s)],
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          WebSplit(
            equal: true,
            main: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Cash flow', style: ts(16, 700, c.text))),
                      const FlowLegend(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FlowChart(months: monthsUpTo(store, month)),
                ],
              ),
            ),
            side: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardTitle('Where it went', trailing: DateFormat('MMMM').format(now)),
                  const SizedBox(height: 16),
                  () {
                    final spending = store.spendingByCategory(month);
                    if (spending.isEmpty) return Text('No spending this month yet.', style: ts(14, 500, c.muted));
                    return SpendingTiles(cats: spending, total: out, onOpen: (cat) => nav.showCategory(cat.id, month, DateTime(month.year, month.month + 1, 0)));
                  }(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          WebSplit(
            equal: true,
            main: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardTitle('Recent entries', link: 'View all', onLink: () => nav.go(WebTab.transactions)),
                  const SizedBox(height: 12),
                  EntryTable(entries: recent.take(6).toList(), empty: 'No entries yet. Use New entry to add one.'),
                ],
              ),
            ),
            side: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardTitle('Accounts', link: 'Manage', onLink: () => nav.go(WebTab.accounts)),
                  const SizedBox(height: 12),
                  for (final a in store.moneyAccounts) AccountLine(account: a),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AccountLine extends StatelessWidget {
  const AccountLine({super.key, required this.account});
  final Account account;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final a = account;
    final sub = store.dueLine(a) ?? a.subtitle;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          WebIcon(a.icon, a.hue, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, c.text)),
                if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(store.hideAmounts ? '••••' : store.money(a.balance, cents: false), style: ts(14, 700, a.balance < 0 ? c.warn : c.text)),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final dark = c.isDark;
    final text = dark ? Colors.white : c.text;
    final muted = dark ? Colors.white.withValues(alpha: 0.72) : c.muted;
    final hidden = store.hideAmounts;
    final total = store.totalBalance;
    final n = store.moneyAccounts.length;
    return GlowCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 20, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('Total balance', style: ts(13, 600, muted))),
                RoundIconButton(
                  icon: hidden ? ms('visibility_off') : ms('visibility'),
                  label: hidden ? 'Show amounts' : 'Hide amounts',
                  onTap: store.toggleHideAmounts,
                  size: 36,
                  background: dark ? Colors.white.withValues(alpha: 0.10) : const Color(0x0D141428),
                  foreground: text,
                ),
              ],
            ),
            const SizedBox(height: 14),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(hidden ? '${store.currency.symbol} ••••••' : store.money(total), maxLines: 1, style: ts(36, 800, text, spacing: -1)),
            ),
            const SizedBox(height: 8),
            Text('Across $n ${n == 1 ? 'account' : 'accounts'}', style: ts(13, 500, muted)),
          ],
        ),
      ),
    );
  }
}
