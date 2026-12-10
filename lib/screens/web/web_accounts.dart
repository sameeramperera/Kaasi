import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../../data/models.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/common.dart';
import '../accounts_screen.dart' show NetWorthSplit, showAddAccountSheet, showLoanSheet, showRepaySheet, showUnarchiveSheet;
import 'web_kit.dart';

class WebAccounts extends StatefulWidget {
  const WebAccounts({super.key});

  @override
  State<WebAccounts> createState() => _WebAccountsState();
}

class _WebAccountsState extends State<WebAccounts> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final nav = WebNav.of(context);
    final accounts = store.moneyAccounts;
    final loans = store.accounts.where((a) => a.isLoan && !a.archived).toList();
    final picked = accounts.where((a) => a.id == _id).firstOrNull ?? accounts.firstOrNull;
    final now = DateTime.now();
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    final have = store.accounts.where((a) => a.balance > 0).length;
    final owe = store.accounts.where((a) => a.balance < 0).length;
    final activity = picked == null
        ? <Entry>[]
        : (store.entries.where((e) => (e.accountId == picked.id || e.toAccountId == picked.id) && e.date.year == now.year && e.date.month == now.month).toList()
            ..sort((a, b) => b.date.compareTo(a.date)));

    return WebPage(
      title: 'Accounts',
      subtitle: '${accounts.length} ${accounts.length == 1 ? 'account' : 'accounts'}',
      actions: [
        WebButton(
          label: 'Transfer',
          icon: 'swap_horiz',
          onTap: () => nav.entry(kind: EntryKind.transfer),
        ),
        WebButton(label: 'Add account', icon: 'add', onTap: () => showAddAccountSheet(context)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WebGrid(
            minWidth: 220,
            children: [
              StatCard(label: 'Net worth', value: amt(store.netWorth), note: 'You have minus you owe'),
              StatCard(
                label: 'You have',
                value: amt(store.youHave),
                note: '$have ${have == 1 ? 'account' : 'accounts'}${store.assets.isEmpty ? '' : ' and ${store.assets.length} ${store.assets.length == 1 ? 'asset' : 'assets'}'}',
                color: c.pos,
              ),
              StatCard(
                label: 'You owe',
                value: amt(store.youOwe),
                note: owe == 0 ? 'Nothing owed' : '$owe ${owe == 1 ? 'account' : 'accounts'}',
                color: store.youOwe > 0 ? c.warn : null,
              ),
            ],
          ),
          const SizedBox(height: 16),
          WebCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const WebLabel('WHAT YOU HAVE'), const SizedBox(height: 12), const NetWorthSplit()]),
          ),
          const SizedBox(height: 16),
          WebGrid(
            minWidth: 190,
            fill: false,
            children: [for (final a in accounts) _AccountCard(account: a, selected: a.id == picked?.id, onTap: () => setState(() => _id = a.id))],
          ),
          if (store.archivedAccounts.isNotEmpty) ...[
            const SizedBox(height: 18),
            const WebLabel('ARCHIVED'),
            const SizedBox(height: 10),
            Opacity(
              opacity: 0.65,
              child: WebGrid(
                minWidth: 190,
                fill: false,
                children: [for (final a in store.archivedAccounts) _AccountCard(account: a, selected: false, onTap: () => showUnarchiveSheet(context, a))],
              ),
            ),
          ],
          const SizedBox(height: 16),
          WebSplit(
            main: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('${picked?.name ?? 'Account'} activity', style: ts(16, 700, c.text))),
                      Text(DateFormat('MMMM yyyy').format(now), style: ts(13, 500, c.muted)),
                      if (picked != null) ...[const SizedBox(width: 14), WebLink('Edit account', onTap: () => showAddAccountSheet(context, editing: picked))],
                    ],
                  ),
                  const SizedBox(height: 12),
                  EntryTable(entries: activity, empty: 'No entries for this account in ${DateFormat('MMMM').format(now)}.'),
                ],
              ),
            ),
            side: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (picked != null) _FixBalance(key: ValueKey(picked.id), account: picked),
                const SizedBox(height: 16),
                WebCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Lend & borrow', style: ts(16, 700, c.text)),
                      const SizedBox(height: 6),
                      Text('Track money you gave or took, and mark it paid back.', style: ts(13, 500, c.muted)),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: WebButton(label: 'I lent', expand: true, onTap: () => showLoanSheet(context)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: WebButton(label: 'I borrowed', expand: true, onTap: () => showLoanSheet(context, lent: false)),
                          ),
                        ],
                      ),
                      for (final l in loans) ...[
                        const SizedBox(height: 8),
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => showRepaySheet(context, l),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                WebIcon(l.icon, l.hue),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(l.name, style: ts(14, 700, c.text)),
                                      Text(l.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                                    ],
                                  ),
                                ),
                                Text(store.hideAmounts ? '••••' : store.money(l.balance.abs()), style: ts(14, 700, l.balance < 0 ? c.warn : c.pos)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account, required this.selected, required this.onTap});
  final Account account;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final a = account;
    final sub = store.accountLine(a);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: selected ? c.link : c.border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WebIcon(a.icon, a.hue),
                const SizedBox(height: 12),
                Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, c.text)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(store.hideAmounts ? '••••' : store.money(a.balance), style: ts(17, 800, a.balance < 0 ? c.warn : c.text)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showWebFixBalance(BuildContext context, Account account) => showDialog<void>(
  context: context,
  barrierColor: context.c.scrim,
  builder: (ctx) => Dialog(
    backgroundColor: Colors.transparent,
    child: SizedBox(
      width: 400,
      child: _FixBalance(account: account, onDone: () => Navigator.of(ctx).pop()),
    ),
  ),
);

class _FixBalance extends StatefulWidget {
  const _FixBalance({super.key, required this.account, this.onDone});
  final Account account;
  final VoidCallback? onDone;

  @override
  State<_FixBalance> createState() => _FixBalanceState();
}

class _FixBalanceState extends State<_FixBalance> {
  final _text = TextEditingController();
  bool _asEntry = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final a = widget.account;
    final v = parseAmount(_text.text);
    final diff = v == null ? null : v - a.balance;
    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Fix balance', style: ts(16, 700, c.text)),
          const SizedBox(height: 6),
          Text('What is really in ${a.name} now?', style: ts(13, 500, c.muted)),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            onChanged: (_) => setState(() {}),
            style: ts(15, 700, c.text),
            inputFormatters: [AmountInputFormatter()],
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            decoration: webInput(context, hint: store.number(a.balance), prefix: store.currency.symbol),
          ),
          if (diff != null && diff != 0) ...[
            const SizedBox(height: 8),
            Text('${diff < 0 ? 'Less' : 'More'} than Kaasi shows by ${store.money(diff.abs())}', style: ts(12, 600, diff < 0 ? c.warn : c.pos)),
            const SizedBox(height: 4),
            CheckboxListTile(
              value: _asEntry,
              onChanged: (x) => setState(() => _asEntry = x ?? false),
              dense: true,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text('Count it as ${diff < 0 ? 'spending' : 'income'}', style: ts(13, 600, c.text)),
              subtitle: Text(_asEntry ? 'Added as an entry under Other.' : 'Kept out of spending, as a balance fix.', style: ts(12, 500, c.muted)),
            ),
          ],
          const SizedBox(height: 10),
          WebButton(
            label: 'Save new balance',
            expand: true,
            onTap: diff == null || diff == 0
                ? null
                : () {
                    store.fixBalance(a.id, v!, asEntry: _asEntry);
                    showToast(context, '${a.name} is now ${store.money(v)}.');
                    setState(_text.clear);
                    widget.onDone?.call();
                  },
          ),
        ],
      ),
    );
  }
}
