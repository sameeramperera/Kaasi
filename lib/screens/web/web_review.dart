import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/category_split.dart';
import '../../data/kaasi_store.dart';
import '../../data/models.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import '../capture_screens.dart';
import '../quick_split_screen.dart';
import '../templates_screen.dart';
import 'web_kit.dart';

class WebReview extends StatefulWidget {
  const WebReview({super.key});

  @override
  State<WebReview> createState() => _WebReviewState();
}

class _WebReviewState extends State<WebReview> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final list = [...store.detections]..sort((a, b) => b.at.compareTo(a.at));
    final cur = list.where((d) => d.id == _id).firstOrNull ?? list.firstOrNull;
    return WebPage(
      title: 'Review',
      subtitle: 'Check auto-detected payments before they are added',
      child: list.isEmpty
          ? WebCard(
              padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
              child: Column(
                children: [
                  WebIcon(ms('check'), Hue.green, size: 56),
                  const SizedBox(height: 14),
                  Text('All caught up', style: ts(18, 800, c.text)),
                  const SizedBox(height: 6),
                  Text('New payments from your bank notifications will show up here.', textAlign: TextAlign.center, style: ts(14, 500, c.muted)),
                ],
              ),
            )
          : WebSplit(
              flex: 2,
              breakAt: 900,
              sideFirst: true,
              main: _Detail(key: ValueKey(cur!.id), d: cur),
              side: WebCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CardTitle('Found payments', trailing: '${list.length} waiting'),
                    const SizedBox(height: 12),
                    for (final d in list) ...[_Item(d: d, selected: d.id == cur.id, onTap: () => setState(() => _id = d.id)), const SizedBox(height: 8)],
                  ],
                ),
              ),
            ),
    );
  }
}

String _when(DateTime t, KaasiStore store) => isToday(t) ? store.time(t) : '${dayLabel(t)} · ${store.time(t)}';

class _Item extends StatelessWidget {
  const _Item({required this.d, required this.selected, required this.onTap});
  final Detection d;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final cat = store.category(d.suggestedCategoryId);
    final acct = store.accounts.where((a) => a.id == d.accountId).firstOrNull?.name;
    return Material(
      color: selected ? c.accentTint : c.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? c.link : Colors.transparent, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              WebIcon(cat?.icon ?? ms(d.isIncome ? 'south_west' : 'north_east'), cat?.hue ?? (d.isIncome ? Hue.green : Hue.orange)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.merchant, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, c.text)),
                    Text([d.source, acct, _when(d.at, store)].whereType<String>().join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(store.hideAmounts ? '••••' : '${d.isIncome ? '+' : '−'}${store.number(d.amount)}', style: ts(14, 700, d.isIncome ? c.pos : c.text)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Detail extends StatefulWidget {
  const _Detail({super.key, required this.d});
  final Detection d;

  @override
  State<_Detail> createState() => _DetailState();
}

enum _As { expense, income, transfer }

class _DetailState extends State<_Detail> {
  late _As _as = widget.d.toAccountId != null ? _As.transfer : (widget.d.isIncome ? _As.income : _As.expense);
  late String? _cat = widget.d.suggestedCategoryId;
  late String _account = widget.d.accountId;
  late String? _other = widget.d.toAccountId;
  late final _name = TextEditingController(text: widget.d.merchant);
  late final _amount = TextEditingController(text: groupDigits(plainAmount(widget.d.amount)));

  /// Splitting between the categories a rule offers.
  bool _splitting = false;
  final Map<String, double?> _typed = {};
  final Map<String, TextEditingController> _splitCtl = {};

  TextEditingController _ctlFor(String id) => _splitCtl.putIfAbsent(id, TextEditingController.new);

  List<double> _splitAmounts(List<String> ids, double total, int decimals) => fillShares(total, [for (final id in ids) _typed[id]], decimals: decimals);

  void _syncSplit(List<String> ids, double total, int decimals, {String? editing}) {
    final a = _splitAmounts(ids, total, decimals);
    for (var i = 0; i < ids.length; i++) {
      if (ids[i] != editing) _ctlFor(ids[i]).text = plainAmount(a[i], decimals: decimals);
    }
  }

  @override
  void dispose() {
    for (final x in _splitCtl.values) {
      x.dispose();
    }
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final d = widget.d;
    final amount = parseAmount(_amount.text);
    final name = _name.text.trim().isEmpty ? d.merchant : _name.text.trim();
    final accounts = {for (final a in store.moneyAccounts) a.id: a.name};
    final income = _as == _As.income;
    final cats = <String, String>{'': 'Choose a category'};
    for (final m in store.categoriesFor(income: income)) {
      cats[m.id] = m.name;
      for (final s in store.subcategoriesOf(m.id)) {
        cats[s.id] = '   ${s.name}';
      }
    }
    final cat = cats.containsKey(_cat) ? _cat! : '';
    final other = _other ?? accounts.keys.firstWhere((id) => id != _account, orElse: () => _account);
    // A rule with several categories: pick one of them, or split between them.
    final offered = d.suggestedCategoryIds.length > 1 && income == d.isIncome && _as != _As.transfer ? d.suggestedCategoryIds : const <String>[];
    final splitting = offered.isNotEmpty && _splitting;
    final total = amount ?? 0;
    final shares = splitting
        ? tidyShares([for (var i = 0; i < offered.length; i++) CategoryShare(offered[i], _splitAmounts(offered, total, store.currency.decimals)[i])])
        : const <CategoryShare>[];
    final splitValid = shares.length > 1 && (shares.fold<double>(0, (t, p) => t + p.amount) - total).abs() < 0.005;
    final splitLeft = total - shares.fold<double>(0, (t, p) => t + p.amount);
    final canAdd = total > 0 && (_as == _As.transfer ? other != _account : (splitting ? splitValid : cat.isNotEmpty));
    Widget field(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [WebLabel(label), const SizedBox(height: 6), child]);

    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: ts(18, 800, c.text)),
                    const SizedBox(height: 4),
                    Text('${d.source} · ${_when(d.at, store)}', style: ts(13, 500, c.muted)),
                  ],
                ),
              ),
              Text(
                store.hideAmounts ? '••••' : '${store.currency.symbol} ${d.isIncome ? '+' : '−'}${store.number(amount ?? 0)}',
                style: ts(22, 800, d.isIncome ? c.pos : c.text, spacing: -0.5),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (d.reason != null || d.suggestedCategoryId != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  AppIcon(ms('star_shine'), size: 15, color: c.link),
                  const SizedBox(width: 8),
                  Expanded(child: Text(d.reason ?? 'Suggested ${store.category(d.suggestedCategoryId)?.name}', style: ts(13, 700, c.link))),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
              child: Text('Not sure about this one. What was it?', style: ts(13, 600, c.muted)),
            ),
          if (d.text.isNotEmpty) ...[const SizedBox(height: 12), Text('"${d.text}"', maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted, height: 1.4))],
          if (offered.isNotEmpty) ...[
            const SizedBox(height: 14),
            const WebLabel('YOUR RULE OFFERS'),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: WebTabs<String>(
                options: {for (final id in offered) id: store.category(id)?.name ?? '', 'split': 'Split'},
                value: splitting ? 'split' : (offered.contains(_cat) ? _cat! : ''),
                onChanged: (v) => setState(() {
                  if (v == 'split') {
                    _splitting = true;
                    _syncSplit(offered, total, store.currency.decimals);
                  } else {
                    _splitting = false;
                    _cat = v;
                  }
                }),
              ),
            ),
            if (splitting) ...[
              const SizedBox(height: 10),
              for (var i = 0; i < offered.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(child: Text(store.category(offered[i])?.name ?? '', style: ts(14, 600, c.text))),
                      SizedBox(
                        width: 140,
                        child: TextField(
                          controller: _ctlFor(offered[i]),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.end,
                          onChanged: (t) => setState(() {
                            _typed[offered[i]] = t.trim().isEmpty ? null : parseAmount(t);
                            _syncSplit(offered, total, store.currency.decimals, editing: offered[i]);
                          }),
                          style: ts(14, 700, _typed[offered[i]] == null ? c.muted : c.text),
                          decoration: webInput(context, prefix: store.currency.symbol),
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                splitValid ? '${store.money(total)} of ${store.money(total)} assigned' : (splitLeft > 0 ? '${store.money(splitLeft)} left to assign' : 'Over by ${store.money(-splitLeft)}'),
                style: ts(12, 700, splitValid ? c.pos : c.warn),
              ),
            ],
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_as != _As.transfer) ...[
                Expanded(
                  flex: 3,
                  child: field(
                    income ? 'Received from' : 'Paid to',
                    TextField(
                      controller: _name,
                      maxLength: 40,
                      textCapitalization: TextCapitalization.words,
                      onChanged: (_) => setState(() {}),
                      style: ts(14, 600, c.text),
                      decoration: webInput(context, hint: d.merchant).copyWith(counterText: ''),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: field(
                  'Amount',
                  TextField(
                    controller: _amount,
                    inputFormatters: [AmountInputFormatter()],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    style: ts(14, 700, c.text),
                    decoration: webInput(context, prefix: store.currency.symbol),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: WebTabs<_As>(
              options: const {_As.expense: 'Expense', _As.income: 'Income', _As.transfer: 'Transfer'},
              value: _as,
              onChanged: (v) => setState(() {
                if ((v == _As.income) != (_as == _As.income)) _cat = null;
                _splitting = false;
                _as = v;
              }),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _as == _As.transfer
                ? [
                    Expanded(
                      child: WebSelect<String>(
                        label: d.isIncome ? 'Into' : 'From',
                        items: accounts,
                        value: _account,
                        width: double.infinity,
                        onChanged: (v) => setState(() => _account = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: WebSelect<String>(
                        label: d.isIncome ? 'From' : 'To',
                        items: accounts,
                        value: other,
                        width: double.infinity,
                        onChanged: (v) => setState(() => _other = v),
                      ),
                    ),
                  ]
                : [
                    Expanded(
                      child: WebSelect<String>(label: 'Category', items: cats, value: cat, width: double.infinity, onChanged: (v) => setState(() {
                        _splitting = false;
                        _cat = v.isEmpty ? null : v;
                      })),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: WebSelect<String>(label: 'Account', items: accounts, value: _account, width: double.infinity, onChanged: (v) => setState(() => _account = v)),
                    ),
                  ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (d.text.isNotEmpty) ...[
                WebButton(
                  label: 'Make template',
                  icon: 'sms',
                  onTap: () => openTemplateEditor(context, sample: d.text),
                ),
                const SizedBox(width: 8),
              ],
              if (!d.isIncome) ...[
                WebButton(
                  label: 'Split',
                  icon: 'call_split',
                  onTap: () => openQuickSplit(context, detection: d),
                ),
                const SizedBox(width: 8),
              ],
              WebButton(
                label: 'Make rule',
                icon: 'tune',
                onTap: () => showRuleSheet(context, contains: d.merchant),
              ),
              const Spacer(),
              WebButton(
                label: 'Ignore',
                onTap: () {
                  store.ignoreDetection(d);
                  showToast(context, 'Ignored ${d.merchant}.');
                },
              ),
              const SizedBox(width: 10),
              WebButton(
                label: 'Add ${_as.name}',
                primary: true,
                onTap: !canAdd
                    ? null
                    : () async {
                        final transfer = _as == _As.transfer;
                        final (from, to) = d.isIncome ? (other, _account) : (_account, other);
                        final changes = transfer
                            ? store.balanceChanges(kind: EntryKind.transfer, amount: amount!, accountId: from, toAccountId: to)
                            : store.balanceChanges(kind: income ? EntryKind.income : EntryKind.expense, amount: amount!, accountId: _account);
                        if (!await confirmOverdraw(context, store, changes) || !context.mounted) return;
                        final ids = transfer
                            ? store.acceptTransfer(d, fromId: from, toId: to, amount: amount)
                            : store.acceptDetection(d, categoryId: splitting ? shares.first.categoryId : cat, accountId: _account, isIncome: income, title: name, amount: amount, splits: splitting ? shares : const []);
                        showToast(context, 'Added ${transfer ? 'transfer' : name}.', onUndo: () => store.undoAccept(d, ids));
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
