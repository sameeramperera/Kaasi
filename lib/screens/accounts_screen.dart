import 'package:material_ui/material_ui.dart';
import 'package:kasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kasi_store.dart';
import '../data/models.dart';
import '../theme/kasi_theme.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import 'settings_screen.dart' show KasiSwitch;
import 'shell.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;

    Widget action(String icon, String label, Swatch sw, VoidCallback onTap) => Expanded(
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: SizedBox(
            height: 78,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTile(icon: icon, swatch: sw, size: 34, iconSize: 18, radius: 12),
                const SizedBox(height: 8),
                Text(label, style: ts(13, 700, c.text)),
              ],
            ),
          ),
        ),
      ),
    );

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: navClearance),
        children: [
          const ScreenHeader(title: 'Accounts'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: KasiCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Net worth', style: ts(13, 600, c.muted)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(store.money(store.netWorth), maxLines: 1, style: ts(34, 800, c.text, spacing: -1)),
                  ),
                  const SizedBox(height: 14),
                  const NetWorthSplit(),
                  const SizedBox(height: 14),
                  Container(height: 1, color: c.border),
                  const SizedBox(height: 14),
                  IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _HaveOwe(label: 'You have', value: store.money(store.youHave), color: c.pos),
                        ),
                        Container(width: 1, color: c.border, margin: const EdgeInsets.symmetric(horizontal: 16)),
                        Expanded(
                          child: _HaveOwe(label: 'You owe', value: store.money(store.youOwe), color: c.warn),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                action(ms('handshake'), 'Lend & borrow', c.swatch(Hue.green), () => showLoanSheet(context)),
                const SizedBox(width: 10),
                action(ms('add'), 'Add account', Swatch(c.link, c.accentTint), () => showAddAccountSheet(context)),
              ],
            ),
          ),
          for (final g in AccountGroup.values)
            if (store.accounts.any((a) => a.group == g && !a.archived)) ...[
              Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: SectionLabel(g.label)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: KasiCard(
                  radius: 24,
                  padding: EdgeInsets.zero,
                  // Clipped so ripples keep to the rounded corners.
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(children: [for (final a in store.accounts.where((a) => a.group == g && !a.archived)) _AccountRow(account: a)]),
                    ),
                  ),
                ),
              ),
            ],
          if (store.archivedAccounts.isNotEmpty) ...[
            const Padding(padding: EdgeInsets.fromLTRB(20, 16, 20, 8), child: SectionLabel('Archived')),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Opacity(
                opacity: 0.6,
                child: KasiCard(
                  radius: 24,
                  padding: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Column(children: [for (final a in store.archivedAccounts) _AccountRow(account: a)]),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// What you have, split into money in accounts and assets.
class NetWorthSplit extends StatelessWidget {
  const NetWorthSplit({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final assets = store.assetsTotal, cash = store.youHave - assets, total = cash + assets;
    final cashColor = c.swatch(Hue.blue).fg, assetColor = c.swatch(Hue.orange).fg;
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    String pct(double v) => total <= 0 ? '' : '  ${(v / total * 100).round()}%';
    Widget part(String label, double v, Color color) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 3, right: 8),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 600, c.muted)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: amt(v), style: ts(15, 800, c.text)),
                        TextSpan(text: pct(v), style: ts(12, 600, c.muted)),
                      ],
                    ),
                    maxLines: 1,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      label: 'Money in accounts ${amt(cash)}, assets ${amt(assets)}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: total <= 0
                  ? ColoredBox(color: c.surface2)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (cash > 0)
                          Expanded(
                            flex: (cash / total * 1000).round().clamp(1, 1000),
                            child: ColoredBox(color: cashColor),
                          ),
                        if (cash > 0 && assets > 0) const SizedBox(width: 3),
                        if (assets > 0)
                          Expanded(
                            flex: (assets / total * 1000).round().clamp(1, 1000),
                            child: ColoredBox(color: assetColor),
                          ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Row(children: [part('Cash & accounts', cash, cashColor), const SizedBox(width: 12), part('Assets', assets, assetColor)]),
        ],
      ),
    );
  }
}

class _HaveOwe extends StatelessWidget {
  const _HaveOwe({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(13, 600, context.c.muted)),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value, maxLines: 1, style: ts(20, 800, color, spacing: -0.5)),
      ),
    ],
  );
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.account});
  final Account account;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => account.archived ? showUnarchiveSheet(context, account) : (account.isLoan ? showRepaySheet(context, account) : showAddAccountSheet(context, editing: account)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              IconTile(icon: account.icon, swatch: c.swatch(account.hue)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(account.name, style: ts(15, 600, c.text)),
                    const SizedBox(height: 2),
                    Text(
                      store.accountLine(account),
                      style: ts(12, store.dueLine(account) != null ? 700 : 500, store.dueLine(account) != null ? c.warn : c.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Text(store.money(account.balance), style: ts(15, 700, c.text)),
              const SizedBox(width: 8),
              Semantics(
                label: account.archived ? 'Unarchive ${account.name}' : (account.isLoan ? 'Record a payment for ${account.name}' : 'Edit ${account.name}'),
                child: AppIcon(ms('chevron_right'), size: 18, color: c.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showFixBalanceSheet(BuildContext context, Account account) {
  final store = context.read<KasiStore>();
  final ctrl = TextEditingController();
  var asEntry = false;
  return showKasiSheet(context, (ctx) {
    final c = ctx.c;
    return StatefulBuilder(
      builder: (ctx, set) {
        final actual = parseAmount(ctrl.text);
        final diff = actual == null ? 0.0 : ((actual - account.balance) * 100).round() / 100;
        final has = actual != null && diff != 0;
        Widget mode(bool entry, String title, String desc) {
          final on = asEntry == entry;
          return Expanded(
            child: GestureDetector(
              onTap: () => set(() => asEntry = entry),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: on ? c.accentTint : c.surface2,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: on ? c.link : c.border, width: on ? 2 : 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ts(14, 700, c.text)),
                    const SizedBox(height: 2),
                    Text(desc, style: ts(12, 500, c.muted)),
                  ],
                ),
              ),
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconTile(icon: account.icon, swatch: c.swatch(account.hue)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fix balance', style: ts(19, 800, c.text)),
                      Text('${account.name} · the app shows ${store.money(account.balance)}', style: ts(13, 500, c.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            BigAmountField(label: "What's really in it now?", controller: ctrl, symbol: store.currency.symbol, onChanged: () => set(() {})),
            const SizedBox(height: 14),
            if (has) ...[
              Row(
                children: [
                  Expanded(child: Text(diff < 0 ? 'Less than the app shows' : 'More than the app shows', style: ts(14, 500, c.muted))),
                  Text(store.money(diff, sign: true), style: ts(16, 800, diff < 0 ? c.warn : c.pos)),
                ],
              ),
              const SizedBox(height: 12),
              Row(children: [mode(false, 'Balance fix', 'Not in your spending'), const SizedBox(width: 8), mode(true, diff < 0 ? 'Expense' : 'Income', 'Shows in Analytics')]),
            ] else
              Text(actual == null ? 'Type the amount you can see in your bank app or wallet.' : 'Matches the app. Nothing to fix.', style: ts(14, 500, c.muted)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(ctx).pop()),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PillButton(
                    label: 'Save new balance',
                    onTap: has
                        ? () {
                            store.fixBalance(account.id, actual, asEntry: asEntry);
                            Navigator.of(ctx).pop();
                            showToast(
                              context,
                              '${account.name} updated. ${store.money(diff.abs())} recorded ${asEntry ? (diff < 0 ? 'as an expense' : 'as income') : 'as a balance fix'}.',
                            );
                          }
                        : null,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  });
}

Future<void> showLoanSheet(BuildContext context, {bool lent = true}) {
  final store = context.read<KasiStore>();
  final person = TextEditingController();
  final amount = TextEditingController();
  var accountId = store.defaultAccountId();
  var date = DateTime.now();
  DateTime? due;
  return showKasiSheet(context, (ctx) {
    final c = ctx.c;
    return StatefulBuilder(
      builder: (ctx, set) {
        final v = parseAmount(amount.text);
        final name = person.text.trim();
        final valid = v != null && v > 0 && name.isNotEmpty;
        final acct = store.account(accountId);
        final recent = store.loanNameSuggestions(name);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Lend or borrow', style: ts(19, 800, c.text)),
            const SizedBox(height: 14),
            Segmented<bool>(options: const {true: 'I lent money', false: 'I borrowed money'}, value: lent, onChanged: (x) => set(() => lent = x)),
            const SizedBox(height: 14),
            Text(lent ? 'Who did you lend to?' : 'Who did you borrow from?', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: c.border),
              ),
              child: TextField(
                controller: person,
                onChanged: (_) => set(() {}),
                style: ts(15, 600, c.text),
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(border: InputBorder.none, hintText: 'Name', hintStyle: ts(15, 500, c.muted)),
              ),
            ),
            if (recent.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in recent)
                    ChoiceChipPill(
                      label: r,
                      selected: false,
                      onTap: () => set(
                        () => person.value = TextEditingValue(
                          text: r,
                          selection: TextSelection.collapsed(offset: r.length),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            BigAmountField(label: 'How much?', controller: amount, symbol: store.currency.symbol, onChanged: () => set(() {})),
            const SizedBox(height: 12),
            Material(
              color: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: c.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () async {
                  final id = await showAccountPicker(ctx, title: lent ? 'Paid from' : 'Received into', current: accountId);
                  if (id != null) set(() => accountId = id);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Row(
                    children: [
                      Expanded(child: Text(lent ? 'Paid from' : 'Received into', style: ts(14, 500, c.muted))),
                      Text(acct.name, style: ts(15, 700, c.text)),
                      const SizedBox(width: 6),
                      AppIcon(ms('chevron_right'), size: 14, color: c.muted),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _DateRow(date: date, onChanged: (d) => set(() => date = d)),
            const SizedBox(height: 8),
            DueDateRow(due: due, onChanged: (d) => set(() => due = d)),
            if (valid) ...[
              const SizedBox(height: 12),
              Text(
                lent
                    ? '${acct.name} goes down by ${store.money(v)}. $name will owe you ${store.money(v)}.'
                    : '${acct.name} goes up by ${store.money(v)}. You will owe $name ${store.money(v)}.',
                style: ts(13, 500, c.muted),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(ctx).pop()),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PillButton(
                    label: lent ? 'Save loan' : 'Save debt',
                    onTap: valid
                        ? () async {
                            if (lent && !await confirmOverdraw(ctx, store, {accountId: -v})) return;
                            if (!ctx.mounted) return;
                            store.addLoan(person: name, amount: v, lent: lent, accountId: accountId, date: date, dueDate: due);
                            Navigator.of(ctx).pop();
                            showToast(context, lent ? 'Saved. $name owes you ${store.money(v)}.' : 'Saved. You owe $name ${store.money(v)}.');
                          }
                        : null,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  });
}

/// Adds an account, or with [editing] changes one. The type stays: switching to or from credit would flip the
/// balance.
Future<void> showAddAccountSheet(BuildContext context, {Account? editing}) {
  final store = context.read<KasiStore>();
  final e = editing;
  final name = TextEditingController(text: e?.name ?? '');
  final amount = TextEditingController();
  var group = e?.group ?? AccountGroup.bank;
  String? icon = e == null ? null : iconKey(e.icon); // null: the type's own icon
  var hue = e?.hue ?? Hue.blue;
  var hueChosen = e != null;
  var tried = false;
  String? archiveNote;
  int? dueDay = e?.dueDay;
  var savings = e?.savings ?? false;
  const icons = ['account_balance', 'savings', 'payments', 'wallet', 'contactless', 'credit_card'];
  String typeIcon(AccountGroup g) => switch (g) {
    AccountGroup.bank => 'account_balance',
    AccountGroup.credit => 'credit_card',
    _ => 'wallet',
  };

  return showKasiSheet(context, (ctx) {
    final c = ctx.c;
    return StatefulBuilder(
      builder: (ctx, set) {
        final v = parseAmount(amount.text) ?? 0;
        final iconName = icon ?? typeIcon(group);
        final problem = tried ? store.accountNameProblem(name.text, exceptId: e?.id) : null;
        final credit = group == AccountGroup.credit;
        final sw = c.swatch(hue);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(e == null ? 'Add account' : 'Edit account', style: ts(19, 800, c.text)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(20)),
              child: Row(
                children: [
                  IconTile(icon: ms(iconName), swatch: sw, size: 44, iconSize: 22, radius: 14),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.text.trim().isEmpty ? 'Account name' : name.text.trim(),
                          style: ts(15, 700, name.text.trim().isEmpty ? c.muted : c.text),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(switch (group) {
                          AccountGroup.bank => 'Bank account',
                          AccountGroup.credit => 'Credit card',
                          _ => 'Cash or wallet',
                        }, style: ts(12, 500, c.muted)),
                      ],
                    ),
                  ),
                  Text(store.money(e != null ? e.balance : (credit ? -v.abs() : v)), style: ts(15, 800, (e != null ? e.balance < 0 : credit && v > 0) ? c.warn : c.text)),
                ],
              ),
            ),
            if (e == null) const SizedBox(height: 14),
            if (e == null)
              Segmented<AccountGroup>(
                options: const {AccountGroup.bank: 'Bank', AccountGroup.cash: 'Cash & wallet', AccountGroup.credit: 'Credit card'},
                value: group,
                height: 40,
                fontSize: 13,
                onChanged: (g) => set(() {
                  group = g;
                  if (!hueChosen) {
                    hue = switch (g) {
                      AccountGroup.bank => Hue.blue,
                      AccountGroup.credit => Hue.purple,
                      _ => Hue.orange,
                    };
                  }
                }),
              ),
            const SizedBox(height: 14),
            Container(
              height: 50,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: problem != null ? c.warn : c.border),
              ),
              child: TextField(
                controller: name,
                maxLength: 24,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) => set(() {}),
                style: ts(15, 600, c.text),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  counterText: '',
                  hintText: switch (group) {
                    AccountGroup.bank => 'Name, e.g. Main bank',
                    AccountGroup.credit => 'Name, e.g. Visa card',
                    _ => 'Name, e.g. eZ Cash',
                  },
                  hintStyle: ts(15, 500, c.muted),
                ),
              ),
            ),
            if (problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(problem, style: ts(12, 600, c.warn)),
              ),
            const SizedBox(height: 14),
            Text('Icon', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final n in icons)
                  Semantics(
                    button: true,
                    selected: n == iconName,
                    label: n.replaceAll('_', ' '),
                    child: GestureDetector(
                      onTap: () => set(() => icon = n),
                      child: Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: n == iconName ? sw.bg : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: n == iconName ? sw.fg : c.border, width: n == iconName ? 2 : 1),
                        ),
                        alignment: Alignment.center,
                        child: AppIcon(ms(n), size: 22, color: n == iconName ? sw.fg : c.text),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Colour', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final h in Hue.values)
                  Semantics(
                    button: true,
                    selected: h == hue,
                    label: h.name,
                    child: GestureDetector(
                      onTap: () => set(() {
                        hue = h;
                        hueChosen = true;
                      }),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c.swatch(h).bg,
                          shape: BoxShape.circle,
                          border: Border.all(color: h == hue ? c.swatch(h).fg : Colors.transparent, width: 2.5),
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(color: c.swatch(h).fg, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (credit) ...[
              const SizedBox(height: 14),
              Material(
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: c.border),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () async {
                    final d = await _pickDueDay(ctx, dueDay);
                    if (d != null) set(() => dueDay = d == 0 ? null : d);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        AppIcon(ms('calendar_today'), size: 16, color: c.muted),
                        const SizedBox(width: 8),
                        Expanded(child: Text('Payment due', style: ts(14, 500, c.muted))),
                        Text(dueDay == null ? 'Not set' : 'Day $dueDay of the month', style: ts(15, 700, dueDay == null ? c.muted : c.text)),
                        const SizedBox(width: 6),
                        AppIcon(ms('chevron_right'), size: 14, color: c.muted),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (!credit) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    AppIcon(ms('savings'), size: 18, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Savings account', style: ts(15, 700, c.text))),
                    const SizedBox(width: 8),
                    KasiSwitch(value: savings, onChanged: (v) => set(() => savings = v)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (e == null)
              BigAmountField(
                label: credit ? 'How much do you owe on it?' : 'How much is in it now?',
                controller: amount,
                symbol: store.currency.symbol,
                autofocus: false,
                onChanged: () => set(() {}),
              )
            else
              Material(
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: c.border),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    showFixBalanceSheet(context, e);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(
                      children: [
                        Expanded(child: Text('Balance', style: ts(14, 500, c.muted))),
                        Text(store.money(e.balance), style: ts(15, 700, c.text)),
                        const SizedBox(width: 10),
                        Text('Fix balance', style: ts(13, 700, c.link)),
                        AppIcon(ms('chevron_right'), size: 14, color: c.link),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(ctx).pop()),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PillButton(
                    label: e == null ? 'Add account' : 'Save changes',
                    onTap: () {
                      if (store.accountNameProblem(name.text, exceptId: e?.id) != null) return set(() => tried = true);
                      Navigator.of(ctx).pop();
                      if (e == null) {
                        final a = store.addAccount(name: name.text, group: group, iconName: iconName, hue: hue, balance: v, dueDay: dueDay, savings: savings);
                        showToast(context, '${a.name} added.');
                      } else {
                        store.updateAccount(e.id, name: name.text, iconName: iconName, hue: hue, dueDay: dueDay, savings: savings);
                        showToast(context, 'Saved.');
                      }
                    },
                  ),
                ),
              ],
            ),
            if (e != null) ...[
              const SizedBox(height: 8),
              // Delete only works while nothing uses the account.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      final why = store.archiveProblem(e.id);
                      if (why != null) return set(() => archiveNote = why);
                      store.archiveAccount(e.id);
                      Navigator.of(ctx).pop();
                      showToast(context, '${e.name} archived. Its entries are kept.');
                    },
                    icon: AppIcon(ms('inventory_2'), size: 16, color: c.warn),
                    label: Text('Archive', style: ts(14, 700, c.warn)),
                  ),
                  Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: 8), color: c.border),
                  TextButton.icon(
                    onPressed: () async {
                      final why = store.deleteProblem(e.id);
                      if (why != null) return set(() => archiveNote = why);
                      if (await _confirmDelete(ctx, store, e) && ctx.mounted) Navigator.of(ctx).pop();
                    },
                    icon: AppIcon(ms('delete'), size: 16, color: c.warn),
                    label: Text('Delete', style: ts(14, 700, c.warn)),
                  ),
                ],
              ),
              if (archiveNote != null) Text(archiveNote!, textAlign: TextAlign.center, style: ts(12, 600, c.muted)),
            ],
          ],
        );
      },
    );
  });
}

Future<int?> _pickDueDay(BuildContext context, int? current) {
  return showKasiSheet<int>(context, (ctx) {
    final c = ctx.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Payment due on day', style: ts(19, 800, c.text)),
        const SizedBox(height: 4),
        Text('In shorter months, days 29–31 fall on the last day.', style: ts(13, 500, c.muted)),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: [
            for (var d = 1; d <= 31; d++)
              Semantics(
                button: true,
                selected: d == current,
                label: 'Day $d',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => Navigator.of(ctx).pop(d),
                  child: Container(
                    decoration: BoxDecoration(color: d == current ? c.accent : c.surface2, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Text('$d', style: ts(15, 700, d == current ? Colors.white : c.text)),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        PillButton(label: 'No due day', primary: false, onTap: () => Navigator.of(ctx).pop(0)),
      ],
    );
  });
}

Future<bool> _confirmDelete(BuildContext context, KasiStore store, Account a) async {
  final balance = a.balance.abs() >= 0.005 ? ' Its balance of ${store.money(a.balance)} goes with it.' : '';
  final ok = await confirmAction(
    context,
    title: 'Delete ${a.name}?',
    message: 'No entries use it, so nothing in your history changes.$balance This can\'t be undone.',
    action: 'Delete',
  );
  if (!ok || !context.mounted) return false;
  store.deleteAccount(a.id);
  showToast(context, '${a.name} deleted.');
  return true;
}

Future<void> showUnarchiveSheet(BuildContext context, Account a) {
  final store = context.read<KasiStore>();
  final n = store.entries.where((e) => e.accountId == a.id || e.toAccountId == a.id).length;
  return showKasiSheet(context, (ctx) {
    final c = ctx.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconTile(icon: a.icon, swatch: c.swatch(a.hue), size: 44, iconSize: 22, radius: 14),
            const SizedBox(width: 12),
            Expanded(child: Text(a.name, style: ts(19, 800, c.text))),
          ],
        ),
        const SizedBox(height: 10),
        Text('Archived. Its $n ${n == 1 ? 'entry stays' : 'entries stay'} in your history. Bring it back to use it again.', style: ts(14, 500, c.muted, height: 1.4)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(ctx).pop()),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: PillButton(
                label: 'Unarchive',
                onTap: () {
                  store.unarchiveAccount(a.id);
                  Navigator.of(ctx).pop();
                  showToast(context, '${a.name} is back.');
                },
              ),
            ),
          ],
        ),
        if (n == 0) ...[
          const SizedBox(height: 8),
          Center(
            child: TextButton.icon(
              onPressed: () async {
                if (await _confirmDelete(ctx, store, a) && ctx.mounted) Navigator.of(ctx).pop();
              },
              icon: AppIcon(ms('delete'), size: 16, color: c.warn),
              label: Text('Delete account', style: ts(14, 700, c.warn)),
            ),
          ),
        ],
      ],
    );
  });
}

Future<void> showRepaySheet(BuildContext context, Account loan) {
  final store = context.read<KasiStore>();
  final amount = TextEditingController();
  final owedToYou = loan.balance > 0;
  final owed = loan.balance.abs();
  var accountId = store.defaultAccountId();
  var date = DateTime.now();
  return showKasiSheet(context, (ctx) {
    final c = ctx.c;
    return StatefulBuilder(
      builder: (ctx, set) {
        final v = parseAmount(amount.text);
        final valid = v != null && v > 0;
        final paid = valid ? (v > owed ? owed : v) : 0.0;
        final left = owed - paid;
        final acct = store.account(accountId);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(owedToYou ? '${loan.name} paid you back' : 'Pay back ${loan.name}', style: ts(19, 800, c.text)),
            const SizedBox(height: 4),
            Text(owedToYou ? '${loan.name} owes you ${store.money(owed)}.' : 'You owe ${loan.name} ${store.money(owed)}.', style: ts(13, 500, c.muted)),
            const SizedBox(height: 12),
            DueDateRow(due: loan.dueDate, onChanged: (d) => set(() => store.setLoanDue(loan.id, d))),
            const SizedBox(height: 14),
            BigAmountField(label: 'How much was paid?', controller: amount, symbol: store.currency.symbol, onChanged: () => set(() {})),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                ChoiceChipPill(label: 'Full · ${store.money(owed)}', selected: valid && paid == owed, onTap: () => set(() => amount.text = plainAmount(owed))),
                ChoiceChipPill(label: 'Half · ${store.money(owed / 2)}', selected: valid && v == owed / 2, onTap: () => set(() => amount.text = plainAmount(owed / 2))),
              ],
            ),
            const SizedBox(height: 12),
            Material(
              color: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: c.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () async {
                  final id = await showAccountPicker(ctx, title: owedToYou ? 'Received into' : 'Paid from', current: accountId);
                  if (id != null) set(() => accountId = id);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  child: Row(
                    children: [
                      Expanded(child: Text(owedToYou ? 'Received into' : 'Paid from', style: ts(14, 500, c.muted))),
                      Text(acct.name, style: ts(15, 700, c.text)),
                      const SizedBox(width: 6),
                      AppIcon(ms('chevron_right'), size: 14, color: c.muted),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _DateRow(date: date, onChanged: (d) => set(() => date = d)),
            if (valid) ...[
              const SizedBox(height: 12),
              Text(
                left < 0.005
                    ? (owedToYou ? 'That settles it. ${loan.name} owes you nothing.' : 'That settles it. You owe ${loan.name} nothing.')
                    : (owedToYou ? '${loan.name} will still owe you ${store.money(left)}.' : 'You will still owe ${loan.name} ${store.money(left)}.'),
                style: ts(13, 600, left < 0.005 ? c.pos : c.muted),
              ),
              if (v > owed) Text('Only ${store.money(owed)} is owed, so that much is recorded.', style: ts(12, 500, c.muted)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(ctx).pop()),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PillButton(
                    label: 'Save payment',
                    onTap: valid
                        ? () async {
                            if (!owedToYou && !await confirmOverdraw(ctx, store, {accountId: -paid})) return;
                            if (!ctx.mounted) return;
                            store.repayLoan(loan.id, paid, accountId: accountId, date: date);
                            Navigator.of(ctx).pop();
                            showToast(
                              context,
                              left < 0.005
                                  ? (owedToYou ? '${loan.name} paid you back in full.' : 'You paid ${loan.name} back in full.')
                                  : (owedToYou
                                        ? '${loan.name} paid ${store.money(paid)}. ${store.money(left)} still to come.'
                                        : 'You paid ${store.money(paid)}. ${store.money(left)} still to pay.'),
                            );
                          }
                        : null,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  });
}

Future<String?> showAccountPicker(BuildContext context, {required String title, required String current}) {
  final store = context.read<KasiStore>();
  return showKasiSheet<String>(context, (ctx) {
    final c = ctx.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: ts(19, 800, c.text)),
        const SizedBox(height: 8),
        for (final a in store.moneyAccounts)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: IconTile(icon: a.icon, swatch: c.swatch(a.hue), size: 40, iconSize: 20, radius: 13),
            title: Text(a.name, style: ts(15, 700, c.text)),
            subtitle: Text(store.money(a.balance), style: ts(12, 500, c.muted)),
            trailing: current == a.id ? AppIcon(ms('check'), color: c.link) : null,
            onTap: () => Navigator.of(ctx).pop(a.id),
          ),
      ],
    );
  });
}

/// When a loan should be paid back; optional.
class DueDateRow extends StatelessWidget {
  const DueDateRow({super.key, required this.due, required this.onChanged});
  final DateTime? due;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = due;
    final overdue = d != null && DateTime(d.year, d.month, d.day).isBefore(DateUtils.dateOnly(DateTime.now()));
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          final now = DateTime.now();
          final picked = await showKasiDatePicker(context, initial: d ?? now.add(const Duration(days: 30)), last: DateTime(now.year + 10), title: 'Due date');
          if (picked != null) onChanged(picked);
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(14, d == null ? 14 : 4, d == null ? 14 : 4, d == null ? 14 : 4),
          child: Row(
            children: [
              AppIcon(ms('event'), size: 16, color: c.muted),
              const SizedBox(width: 8),
              Expanded(child: Text('Due', style: ts(14, 500, c.muted))),
              if (d == null) ...[
                Text('Add a date', style: ts(15, 700, c.link)),
                const SizedBox(width: 6),
                AppIcon(ms('chevron_right'), size: 14, color: c.muted),
              ] else ...[
                Text(
                  dayLabel(d, pattern: 'EEE, d MMM', otherYear: 'd MMM yyyy'),
                  style: ts(15, 700, overdue ? c.warn : c.text),
                ),
                IconButton(
                  tooltip: 'No due date',
                  onPressed: () => onChanged(null),
                  icon: AppIcon(ms('close'), size: 16, color: c.muted),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DateRow extends StatelessWidget {
  const _DateRow({required this.date, required this.onChanged});
  final DateTime date;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final label = dayLabel(date, pattern: 'EEE, d MMM', otherYear: 'd MMM yyyy', dated: true);
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          final d = await showKasiDatePicker(context, initial: date, last: DateTime.now());
          if (d != null) onChanged(d);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              AppIcon(ms('calendar_today'), size: 16, color: c.muted),
              const SizedBox(width: 8),
              Expanded(child: Text('When', style: ts(14, 500, c.muted))),
              Text(label, style: ts(15, 700, c.text)),
              const SizedBox(width: 6),
              AppIcon(ms('chevron_right'), size: 14, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class BigAmountField extends StatelessWidget {
  const BigAmountField({super.key, required this.label, required this.controller, required this.symbol, required this.onChanged, this.autofocus = true});
  final String label;
  final bool autofocus;
  final TextEditingController controller;
  final String symbol;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.link, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: ts(12, 700, c.muted)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(symbol, style: ts(20, 700, c.muted)),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: controller,
                  autofocus: autofocus,
                  onChanged: (_) => onChanged(),
                  inputFormatters: [AmountInputFormatter()],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: ts(30, 800, c.text, spacing: -1),
                  decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: '0', hintStyle: ts(30, 800, c.muted.withValues(alpha: 0.4))),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
