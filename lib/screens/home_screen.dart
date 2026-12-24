import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';
import '../widgets/morning_check.dart';
import 'accounts_screen.dart' show showFixBalanceSheet;
import 'add_entry_screen.dart';
import 'entry_view.dart';
import 'history_screen.dart';
import 'shell.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final now = DateTime.now();
    final today = store.entriesOn(now);
    // A split payment shows a row for each category it went to.
    final rows = <(Entry, String?, double)>[
      for (final e in today)
        if (e.isSplit)
          for (final p in e.splits) (e, p.categoryId, p.amount)
        else
          (e, null, e.amount),
    ];
    // Income minus expenses; transfers and balance fixes aren't money earned or spent.
    final net = today.fold<double>(0, (t, e) => e.kind == EntryKind.income ? t + e.amount : (e.kind == EntryKind.expense ? t - e.amount : t));
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: navClearance),
        children: [
          ScreenHeader(title: 'Overview', overline: DateFormat('EEE, d MMMM').format(now)),
          const SizedBox(height: 18),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 20), child: _BalanceCard()),
          if (store.needsMorningCheck) ...[
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: KaasiCard(
                radius: 24,
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: MorningCheck(
                    onFix: (a) => showFixBalanceSheet(context, a),
                    button: (label, onTap) => PillButton(label: label, onTap: onTap, height: 48),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(child: Text('Accounts', style: ts(17, 700, c.text, spacing: -0.2))),
                Text('${store.moneyAccounts.length} accounts', style: ts(13, 500, c.muted)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const AccountsRow(),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Text('Today', style: ts(17, 700, c.text, spacing: -0.2)),
                if (today.any((e) => e.kind == EntryKind.income || e.kind == EntryKind.expense)) ...[
                  const SizedBox(width: 10),
                  Text(
                    store.hideAmounts ? '••••' : '${net > 0 ? '+' : (net < 0 ? '−' : '')}${store.money(net.abs())}',
                    style: ts(15, 700, net > 0 ? c.pos : c.muted),
                  ),
                ],
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
                  child: Text('History', style: ts(14, 600, c.link)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: KaasiCard(
              radius: 24,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: today.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('Nothing recorded today yet. Tap + to add your first entry.', style: ts(14, 500, c.muted)),
                    )
                  : Column(
                      children: [for (final r in rows) EntryRow(entry: r.$1, part: r.$2 == null ? null : r.$3, partCategoryId: r.$2)],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final dark = c.isDark;
    final now = DateTime.now();
    final hidden = store.hideAmounts;
    final text = dark ? Colors.white : c.text;
    final muted = dark ? Colors.white.withValues(alpha: 0.72) : c.muted;
    final line = dark ? Colors.white.withValues(alpha: 0.10) : const Color(0x14141428);
    final total = store.totalBalance;
    // Split after rounding, so 9.999 shows as 10.00.
    final shown = store.number(total.abs());
    final whole = shown.substring(0, shown.length - 3);
    final cents = shown.substring(shown.length - 3);

    Widget flow(String icon, Color iconColor, String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Text(label, style: ts(12, 600, muted)),
            ],
          ),
          const SizedBox(height: 4),
          Text(value, style: ts(17, 700, text)),
        ],
      ),
    );

    return GlowCard(
      child: Padding(
        padding: const EdgeInsets.all(22),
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
                  size: 38,
                  background: dark ? Colors.white.withValues(alpha: 0.10) : const Color(0x0D141428),
                  foreground: text,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(store.currency.symbol, style: ts(20, 700, text.withValues(alpha: 0.7))),
                const SizedBox(width: 6),
                Text(hidden ? '••••••' : '${total < 0 ? '−' : ''}$whole', style: ts(38, 800, text, spacing: -1)),
                if (!hidden) Text(cents, style: ts(22, 700, text.withValues(alpha: 0.6))),
              ],
            ),
            const SizedBox(height: 16),
            Container(height: 1, color: line),
            const SizedBox(height: 16),
            Row(
              children: [
                flow(ms('south_west'), dark ? const Color(0xFF5BE0A4) : c.pos, 'In this month', hidden ? '••••' : '+${store.number(store.incomeIn(now))}'),
                const SizedBox(width: 12),
                flow(ms('north_east'), dark ? const Color(0xFFFFAE73) : c.warn, 'Out this month', hidden ? '••••' : '−${store.number(store.spentIn(now))}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Accounts two to a page.
class AccountsRow extends StatefulWidget {
  const AccountsRow({super.key});

  @override
  State<AccountsRow> createState() => _AccountsRowState();
}

class _AccountsRowState extends State<AccountsRow> {
  final _page = PageController();
  int _index = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final items = <Widget>[for (final a in store.moneyAccounts) _AccountCard(account: a)];
    final pages = (items.length / 2).ceil();
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          height: 124,
          child: PageView.builder(
            controller: _page,
            itemCount: pages,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, p) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Row(
                children: [
                  Expanded(child: items[p * 2]),
                  const SizedBox(width: 10),
                  Expanded(child: p * 2 + 1 < items.length ? items[p * 2 + 1] : const SizedBox()),
                ],
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < pages; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _index ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(color: i == _index ? c.link : c.track, borderRadius: BorderRadius.circular(3)),
              ),
          ],
        ),
      ],
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account});
  final Account account;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    return KaasiCard(
      radius: 22,
      shadow: false,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: account.icon, swatch: c.swatch(account.hue), size: 34, iconSize: 18, radius: 11),
          const Spacer(),
          Text(account.name, style: ts(13, 500, c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          // Shrinks large balances to fit the card.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(store.hideAmounts ? '••••' : store.money(account.balance), style: ts(16, 700, c.text), maxLines: 1),
          ),
        ],
      ),
    );
  }
}

/// Tapping it shows the entry; editing is a tap on the pencil there.
class EntryRow extends StatelessWidget {
  const EntryRow({super.key, required this.entry, this.part, this.partCategoryId});
  final Entry entry;

  /// For a split payment seen from one category: what went there. The whole amount is shown small underneath.
  final double? part;

  /// With [part]: the category that part went to, shown in place of the split.
  final String? partCategoryId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final cat = store.category(partCategoryId ?? entry.categoryId);
    String? name(String? id) => store.accounts.where((a) => a.id == id).firstOrNull?.name;
    final isIn = entry.kind == EntryKind.income;
    final tr = entry.kind == EntryKind.transfer;
    final fix = entry.kind == EntryKind.balanceFix;
    final icon = cat?.icon ?? ms(fix ? 'tune' : 'swap_horiz');
    final sw = c.swatch(cat?.hue ?? (tr ? Hue.blue : Hue.gray));
    final shown = part ?? entry.amount;
    final amount = store.hideAmounts ? '••••' : '${isIn ? '+' : (entry.kind == EntryKind.expense ? '−' : '')}${store.number(shown)}';
    final where = tr
        ? '${name(entry.accountId) ?? '?'} → ${(entry.toGoalId != null ? store.transferTarget(entry) : name(entry.toAccountId)) ?? '?'}'
        : [
            entry.isSplit && partCategoryId == null
                ? entry.splits.map((p) => store.category(p.categoryId)?.name).whereType<String>().join(' + ')
                : (cat == null ? null : (cat.isSub ? '${store.category(cat.parentId)?.name} › ${cat.name}' : cat.name)),
            name(entry.accountId),
          ].whereType<String>().join(' · ');
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => showEntryView(
          context,
          entry,
          onEdit: () => Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => AddEntryScreen(editing: entry))),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              IconTile(icon: icon, swatch: sw),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.title, style: ts(15, 600, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(where, style: ts(12, 500, c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                        if (entry.auto) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(999)),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AppIcon(ms('star_shine'), size: 11, color: c.link),
                                const SizedBox(width: 3),
                                Text('Auto', style: ts(11, 700, c.link)),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(amount, style: ts(15, 700, isIn ? c.pos : c.text)),
                  const SizedBox(height: 3),
                  Text(part != null && !store.hideAmounts ? 'of ${store.number(entry.amount)}' : store.time(entry.date), style: ts(11, 500, c.muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
