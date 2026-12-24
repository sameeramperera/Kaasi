import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'quick_split_screen.dart';

/// Asks first; true when the user chose Delete.
Future<bool> confirmEntryDelete(BuildContext context, Entry e) async {
  final store = context.read<KaasiStore>();
  final sure = await showKaasiSheet<bool>(context, (ctx) {
    final c = ctx.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Delete this entry?', style: ts(19, 800, c.text)),
        const SizedBox(height: 8),
        Text("${e.title} · ${store.money(e.amount)}. Balances go back to how they were before it. This can't be undone.", style: ts(14, 500, c.muted, height: 1.4)),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: PillButton(label: 'Keep it', primary: false, onTap: () => Navigator.of(ctx).pop(false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Material(
                color: c.warn,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => Navigator.of(ctx).pop(true),
                  child: SizedBox(
                    height: 54,
                    child: Center(child: Text('Delete', style: ts(15, 700, Colors.white))),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  });
  return sure == true;
}

/// A read-only look at an entry, with a pencil to edit it and a bin to delete it.
Future<void> showEntryView(BuildContext context, Entry entry, {required VoidCallback onEdit}) => showKaasiSheet<void>(context, (_) => _EntryView(id: entry.id, onEdit: onEdit));

class _EntryView extends StatelessWidget {
  const _EntryView({required this.id, required this.onEdit});
  final String id;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final e = store.entries.where((x) => x.id == id).firstOrNull;
    if (e == null) return const SizedBox.shrink();
    final cat = store.category(e.categoryId);
    final parent = cat?.isSub == true ? store.category(cat!.parentId) : null;
    String name(String? id) => store.accounts.where((a) => a.id == id).firstOrNull?.name ?? '—';
    final isIn = e.kind == EntryKind.income, tr = e.kind == EntryKind.transfer, fix = e.kind == EntryKind.balanceFix;
    final sw = c.swatch(cat?.hue ?? (tr ? Hue.blue : Hue.gray));
    final sign = isIn ? '+' : (e.kind == EntryKind.expense ? '−' : '');
    final amountColor = isIn ? c.pos : c.text;
    final kind = switch (e.kind) {
      EntryKind.expense => 'Expense',
      EntryKind.income => 'Income',
      EntryKind.transfer => 'Transfer',
      EntryKind.balanceFix => 'Balance fix',
    };
    final now = DateTime.now();
    final day = DateUtils.isSameDay(e.date, now)
        ? 'Today'
        : DateUtils.isSameDay(e.date, now.subtract(const Duration(days: 1)))
        ? 'Yesterday'
        : DateFormat(e.date.year == now.year ? 'EEE, d MMM' : 'EEE, d MMM y').format(e.date);

    Widget row(String label, String value, {String? icon, Swatch? swatch}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(width: 96, child: Text(label, style: ts(13, 600, c.muted))),
          if (icon != null) ...[IconTile(icon: icon, swatch: swatch ?? sw, size: 26, iconSize: 14, radius: 8), const SizedBox(width: 8)],
          Expanded(child: Text(value, style: ts(15, 700, c.text))),
        ],
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(icon: cat?.icon ?? ms(fix ? 'tune' : 'swap_horiz'), swatch: sw, size: 52, iconSize: 26, circle: true),
            const Spacer(),
            if (e.kind == EntryKind.expense && store.moneyAccounts.any((a) => a.id == e.accountId)) ...[
              RoundIconButton(
                icon: ms('call_split'),
                label: 'Split this bill',
                onTap: () {
                  Navigator.of(context).pop();
                  openQuickSplit(context, entry: e);
                },
              ),
              const SizedBox(width: 8),
            ],
            if (store.canEdit(e)) ...[
              RoundIconButton(
                icon: ms('edit'),
                label: 'Edit entry',
                onTap: () {
                  Navigator.of(context).pop();
                  onEdit();
                },
              ),
              const SizedBox(width: 8),
              RoundIconButton(
                icon: ms('delete'),
                label: 'Delete entry',
                foreground: c.warn,
                onTap: () async {
                  if (!await confirmEntryDelete(context, e) || !context.mounted) return;
                  Navigator.of(context).pop();
                  store.deleteEntry(e.id);
                  showToast(context, 'Entry deleted.');
                },
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        Text(e.title.isEmpty ? kind : e.title, style: ts(20, 800, c.text)),
        const SizedBox(height: 4),
        Text(store.hideAmounts ? '••••' : '$sign${store.money(e.amount)}', style: ts(32, 800, amountColor, spacing: -0.8)),
        const SizedBox(height: 10),
        Divider(height: 1, color: c.border),
        row('Type', kind),
        if (cat != null) row('Category', parent == null ? cat.name : '${parent.name} › ${cat.name}', icon: cat.icon),
        if (tr) ...[row('From', name(e.accountId)), row('To', e.toGoalId != null ? (store.transferTarget(e) ?? '?') : name(e.toAccountId))] else row(isIn ? 'Received into' : 'Paid from', name(e.accountId)),
        row('When', '$day, ${store.time(e.date)}'),
        if (e.note.trim().isNotEmpty) row('Note', e.note.trim()),
        if (e.auto) row('Added from', 'A notification or a scanned bill'),
        if (fix)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text("A balance fix can't be changed. Fix the balance again to correct it.", style: ts(12, 600, c.muted, height: 1.4)),
          ),
      ],
    );
  }
}
