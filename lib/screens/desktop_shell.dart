import 'package:material_ui/material_ui.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/history_filter.dart';
import '../data/models.dart';
import '../services/notification_log.dart';
import '../theme/kaasi_theme.dart';
import 'quick_split_screen.dart';
import 'web/web_accounts.dart';
import 'web/web_analytics.dart';
import 'web/web_assets.dart';
import 'web/web_entry_dialog.dart';
import 'web/web_kit.dart';
import 'web/web_overview.dart';
import 'web/web_review.dart';
import 'web/web_settings.dart';
import 'web/web_bills.dart';
import 'web/web_goals.dart';
import 'web/web_lend_borrow.dart';
import 'web/web_subscriptions.dart';
import 'web/web_transactions.dart';

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  WebTab _tab = WebTab.overview;

  final _query = ValueNotifier<String>('');

  final _preset = ValueNotifier<HistoryFilter?>(null);

  @override
  void initState() {
    super.initState();
    NotificationLog.refresh(context.read<KaasiStore>());
  }

  @override
  void dispose() {
    _query.dispose();
    _preset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Sidebar(tab: _tab, onTab: (t) => setState(() => _tab = t)),
          Expanded(
            child: WebNav(
              go: (t) => setState(() => _tab = t),
              search: (q) => setState(() {
                _query.value = q;
                _tab = WebTab.transactions;
              }),
              entry: ({EntryKind kind = EntryKind.expense, Entry? editing}) => showWebEntryDialog(context, kind: kind, editing: editing),
              showCategory: (id, from, to) => setState(() {
                _query.value = '';
                _preset.value = HistoryFilter(period: HistoryPeriod.custom, from: from, to: to, categoryIds: {id});
                _tab = WebTab.transactions;
              }),
              child: Builder(
                builder: (context) => switch (_tab) {
                  WebTab.overview => const WebOverview(),
                  WebTab.transactions => WebTransactions(query: _query, preset: _preset),
                  WebTab.analytics => const WebAnalytics(),
                  WebTab.accounts => const WebAccounts(),
                  WebTab.goals => const WebGoals(),
                  WebTab.subscriptions => const WebSubscriptions(),
                  WebTab.bills => const WebBills(),
                  WebTab.lend => const WebLendBorrow(),
                  WebTab.assets => const WebAssets(),
                  WebTab.review => const WebReview(),
                  WebTab.settings => const WebSettings(),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.tab, required this.onTab});
  final WebTab tab;
  final ValueChanged<WebTab> onTab;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final review = context.select<KaasiStore, int>((s) => s.detections.length);
    Widget item(WebTab t, String icon, String label, {int badge = 0}) =>
        _NavItem(icon: icon, label: label, badge: badge, selected: tab == t, onTap: () => onTab(t));
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(right: BorderSide(color: c.border)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 22),
            child: Row(
              children: [
                const KaasiLogo(size: 34),
                const SizedBox(width: 10),
                Text('Kaasi', style: ts(20, 800, c.text, spacing: -0.4)),
              ],
            ),
          ),
          item(WebTab.overview, 'home', 'Overview'),
          item(WebTab.transactions, 'history', 'Transactions'),
          item(WebTab.analytics, 'bar_chart', 'Analytics'),
          item(WebTab.accounts, 'account_balance_wallet', 'Accounts'),
          item(WebTab.goals, 'flag', 'Goals'),
          item(WebTab.subscriptions, 'autorenew', 'Subscriptions'),
          item(WebTab.bills, 'receipt_long', 'Bills'),
          item(WebTab.lend, 'handshake', 'Lend & borrow'),
          item(WebTab.assets, 'real_estate_agent', 'Assets'),
          // Opens as a dialog over the page, like the phone's menu does.
          _NavItem(icon: 'call_split', label: 'Quick split', selected: false, onTap: () => openQuickSplit(context)),
          item(WebTab.review, 'inbox', 'Review', badge: review),
          item(WebTab.settings, 'settings', 'Settings'),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c.pos, shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text('Your data is on your phone', style: ts(12, 600, c.muted))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.onTap, this.selected = false, this.badge = 0});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected ? c.accentTint : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              height: 44,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    AppIcon(ms(icon), size: 20, color: selected ? c.link : c.muted),
                    const SizedBox(width: 12),
                    Expanded(child: Text(label, style: ts(14, selected ? 700 : 600, selected ? c.text : c.muted))),
                    if (badge > 0)
                      Container(
                        constraints: const BoxConstraints(minWidth: 20),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFFF6B4A), borderRadius: BorderRadius.circular(10)),
                        child: Text('$badge', style: ts(11, 800, const Color(0xFF1A0A05))),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
