import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../data/subscription.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import 'accounts_screen.dart' show BigAmountField;

/// Asks how [day]'s payment was made, then marks it paid and says so.
Future<void> markSubscriptionPaid(BuildContext context, Subscription sub, DateTime day) async {
  final store = context.read<KaasiStore>();
  final done = await showKaasiSheet<_Paid>(context, (_) => _PaymentSheet(sub: sub, day: day));
  if (done == null || !context.mounted) return;
  final month = DateFormat('MMM').format(day);
  if (done.linked != null) {
    store.linkSubscriptionPayment(sub, day, done.linked!);
    showToast(context, '$month marked paid with the expense you chose.', onUndo: () => store.unlinkSubscriptionPayment(sub, day));
  } else {
    final ids = store.paySubscription(sub, day, amount: done.amount, accountId: done.accountId, date: done.date, note: done.note);
    showToast(context, '${sub.name} marked paid and added to expenses.', onUndo: () => store.undoSubscriptionPayment(sub, day, ids));
  }
}

class _Paid {
  const _Paid.link(String id) : linked = id, amount = null, accountId = null, date = null, note = '';
  const _Paid.create({required this.amount, required this.accountId, required this.date, required this.note}) : linked = null;
  final String? linked;
  final double? amount;
  final String? accountId;
  final DateTime? date;
  final String note;
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.sub, required this.day});
  final Subscription sub;
  final DateTime day;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  late final KaasiStore _store = context.read<KaasiStore>();
  late final _amount = TextEditingController(text: groupDigits(plainAmount(widget.sub.price)));
  final _note = TextEditingController();
  late String _account = _initialAccount();
  late DateTime _date = _initialDate();
  String? _linked;
  late final List<Entry> _all = _findCandidates();
  final _search = TextEditingController();
  final _listScroll = ScrollController();
  DateTime? _filterDay;

  String _initialAccount() {
    final a = widget.sub.accountId;
    return a != null && _store.accounts.any((x) => x.id == a) ? a : _store.defaultAccountId();
  }

  DateTime _initialDate() {
    final now = _store.now;
    final today = DateTime(now.year, now.month, now.day);
    return widget.day.isAfter(today) ? today : widget.day;
  }

  /// Every unlinked expense, the likeliest match first: same name, same price, then nearest the payment day.
  List<Entry> _findCandidates() {
    final day = widget.day;
    int gap(Entry e) => DateTime(e.date.year, e.date.month, e.date.day).difference(day).inDays.abs();
    final list = _store.linkableExpenses().toList();
    double score(Entry e) {
      final sameName = e.title.toLowerCase().contains(widget.sub.name.toLowerCase()) ? 0 : 1;
      final sameAmount = (e.amount - widget.sub.price).abs() < 0.005 ? 0 : 1;
      return sameName * 100000 + sameAmount * 50000 + gap(e).toDouble();
    }

    list.sort((a, b) => score(a).compareTo(score(b)));
    return list;
  }

  /// [_all] narrowed by the search text and the chosen day.
  List<Entry> _shown() {
    final q = _search.text.trim().toLowerCase();
    final day = _filterDay;
    return _all.where((e) {
      if (day != null && (e.date.year != day.year || e.date.month != day.month || e.date.day != day.day)) return false;
      if (q.isEmpty) return true;
      final hay = [e.title, e.note, _store.category(e.categoryId)?.name ?? '', _store.account(e.accountId).name, plainAmount(e.amount), e.amount.toStringAsFixed(2)].join(' ').toLowerCase();
      return hay.contains(q);
    }).toList();
  }

  @override
  void dispose() {
    _search.dispose();
    _listScroll.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(t, style: ts(11, 800, context.c.muted)),
  );

  Widget _row(Entry e, KaasiStore store) {
    final c = context.c;
    final on = _linked == e.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: on ? c.accentTint : c.surface2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: on ? c.link : Colors.transparent, width: 2)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _linked = on ? null : e.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title.isEmpty ? 'Expense' : e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, c.text)),
                      Text('${DateFormat('EEE d MMM yyyy').format(e.date)} · ${store.account(e.accountId).name}', style: ts(12, 500, c.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(store.hideAmounts ? '••••' : store.money(e.amount), style: ts(14, 800, c.text)),
                if (on) ...[const SizedBox(width: 8), AppIcon(ms('check_circle'), size: 18, color: c.link)],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final amount = parseAmount(_amount.text);
    final ok = _linked != null || (amount != null && amount > 0);
    final month = DateFormat('MMMM yyyy').format(widget.day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Mark ${widget.sub.name} as paid', style: ts(20, 800, c.text)),
        const SizedBox(height: 4),
        Text('Payment for $month', style: ts(13, 500, c.muted)),
        if (_all.isNotEmpty) ...[
          _label('ALREADY SAVED AN EXPENSE? (OPTIONAL)'),
          Text('Pick it to count it as this payment, so it is not added twice.', style: ts(12, 500, c.muted)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                AppIcon(ms('search'), size: 18, color: c.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    style: ts(14, 500, c.text),
                    decoration: InputDecoration(border: InputBorder.none, hintText: 'Search name, category, account or amount', hintStyle: ts(14, 500, c.muted)),
                  ),
                ),
                if (_search.text.isNotEmpty)
                  InkWell(
                    onTap: () => setState(_search.clear),
                    child: Padding(padding: const EdgeInsets.all(4), child: AppIcon(ms('close'), size: 18, color: c.muted)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              ChoiceChipPill(
                label: _filterDay == null ? 'Any date' : DateFormat('EEE d MMM yyyy').format(_filterDay!),
                selected: _filterDay != null,
                onTap: () async {
                  final today = DateTime(store.now.year, store.now.month, store.now.day);
                  final d = await showKaasiDatePicker(context, initial: _filterDay ?? (widget.day.isAfter(today) ? today : widget.day), last: today, title: 'Expenses on');
                  if (d != null && mounted) setState(() => _filterDay = d);
                },
              ),
              if (_filterDay != null)
                TextButton(onPressed: () => setState(() => _filterDay = null), child: Text('Clear date', style: ts(12, 700, c.link))),
            ],
          ),
          const SizedBox(height: 8),
          Builder(
            builder: (_) {
              final shown = _shown();
              if (shown.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text('No expenses match.', textAlign: TextAlign.center, style: ts(13, 500, c.muted)),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        Text('${shown.length} ${shown.length == 1 ? 'expense' : 'expenses'}', style: ts(12, 800, c.text)),
                        const Spacer(),
                        if (shown.length > 3) ...[
                          AppIcon(ms('swap_vert'), size: 14, color: c.muted),
                          const SizedBox(width: 2),
                          Text('Scroll for more', style: ts(12, 600, c.muted)),
                        ],
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(8, 8, 4, 2),
                    decoration: BoxDecoration(
                      color: c.surface2.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: c.track, width: 1.5),
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: Scrollbar(
                        controller: _listScroll,
                        thumbVisibility: true,
                        child: ListView.builder(
                          controller: _listScroll,
                          shrinkWrap: true,
                          padding: const EdgeInsets.only(right: 8),
                          itemCount: shown.length,
                          itemBuilder: (_, i) => _row(shown[i], store),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        if (_linked == null) ...[
          _label('PAYMENT DETAILS'),
          BigAmountField(label: 'Amount paid', controller: _amount, symbol: store.currency.symbol, autofocus: false, onChanged: () => setState(() {})),
          _label('DATE'),
          Align(
            alignment: Alignment.centerLeft,
            child: ChoiceChipPill(
              label: DateFormat('EEE d MMM yyyy').format(_date),
              selected: false,
              onTap: () async {
                final today = DateTime(store.now.year, store.now.month, store.now.day);
                final d = await showKaasiDatePicker(context, initial: _date, last: today, title: 'Payment date');
                if (d != null && mounted) setState(() => _date = d);
              },
            ),
          ),
          _label('PAID FROM'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final a in store.moneyAccounts) ChoiceChipPill(label: a.name, selected: _account == a.id, onTap: () => setState(() => _account = a.id))],
          ),
          _label('NOTE'),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
            child: TextField(
              controller: _note,
              maxLength: 200,
              style: ts(14, 500, c.text),
              decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'Optional', hintStyle: ts(14, 500, c.muted)),
            ),
          ),
        ],
        const SizedBox(height: 20),
        PillButton(
          label: _linked != null ? 'Use this expense' : 'Mark as paid',
          onTap: !ok
              ? null
              : () {
                  if (_linked != null) return Navigator.of(context).pop(_Paid.link(_linked!));
                  final now = store.now;
                  final date = DateTime(_date.year, _date.month, _date.day, now.hour, now.minute);
                  Navigator.of(context).pop(_Paid.create(amount: amount, accountId: _account, date: date, note: _note.text.trim()));
                },
        ),
      ],
    );
  }
}
