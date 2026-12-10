import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/entries_csv.dart';
import '../../data/kaasi_store.dart';
import '../../data/history_filter.dart';
import '../../data/models.dart';
import '../../platform/platform.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/date_sheet.dart';
import '../quick_split_screen.dart';
import 'web_kit.dart';

class WebTransactions extends StatefulWidget {
  const WebTransactions({super.key, required this.query, required this.preset});

  final ValueNotifier<String> query;

  final ValueNotifier<HistoryFilter?> preset;

  @override
  State<WebTransactions> createState() => _WebTransactionsState();
}

const _page = 100;

class _WebTransactionsState extends State<WebTransactions> {
  HistoryFilter _f = const HistoryFilter();
  int _shown = _page;

  @override
  void initState() {
    super.initState();
    final p = widget.preset.value;
    if (p != null) {
      _f = p;
      widget.preset.value = null;
    }
  }

  void _set(HistoryFilter f) => setState(() {
    _f = f;
    _shown = _page;
  });

  Future<void> _pickDays() async {
    final now = DateTime.now();
    final last = DateTime(now.year + 5, 12, 31);
    final from = await showKaasiDatePicker(context, title: 'From', initial: _f.from ?? DateTime(now.year, now.month), last: last);
    if (from == null || !mounted) return;
    final to = await showKaasiDatePicker(context, title: 'To', initial: from.isAfter(now) ? from : now, last: last);
    if (to == null || !mounted) return;
    final (a, b) = to.isBefore(from) ? (to, from) : (from, to);
    _set(_f.copyWith(period: HistoryPeriod.custom, from: a, to: b));
  }

  void _export(KaasiStore store, List<Entry> list) {
    saveTextFile('kaasi-${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv', entriesCsv(store, list));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final now = DateTime.now();
    return ValueListenableBuilder<String>(
      valueListenable: widget.query,
      builder: (context, query, _) {
        String? parentOf(String id) => store.category(id)?.parentId;
        final list = store.entries.where((e) => _f.matches(e, parentOf, now, weekStart: store.weekStart) && store.matchesSearch(e, query)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        double sum(EntryKind k) => list.where((e) => e.kind == k).fold(0, (s, e) => s + e.amount);
        final inn = sum(EntryKind.income), out = sum(EntryKind.expense), moved = sum(EntryKind.transfer);
        String amt(double v, [String sign = '']) => store.hideAmounts ? '••••' : '$sign${store.money(v)}';
        final kind = _f.kinds.length == 1 ? _f.kinds.first : null;

        final periods = <String, String>{
          for (final p in HistoryPeriod.values)
            if (p != HistoryPeriod.custom) p.name: HistoryFilter(period: p).periodLabel(now),
          if (_f.period == HistoryPeriod.custom) 'custom': _f.periodLabel(now),
          'pick': 'Pick days…',
        };
        final cats = <String, String>{'': 'All categories'};
        for (final income in [false, true]) {
          for (final m in store.categoriesFor(income: income)) {
            cats[m.id] = m.name;
            for (final s in store.subcategoriesOf(m.id)) {
              cats[s.id] = '   ${s.name}';
            }
          }
        }

        return WebPage(
          title: 'Transactions',
          subtitle: 'Every entry, in one table',
          actions: [
            WebButton(label: 'Quick split', icon: 'call_split', onTap: () => openQuickSplit(context)),
            WebButton(label: 'Export CSV', icon: 'description', onTap: list.isEmpty ? null : () => _export(store, list)),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.end,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  WebTabs<EntryKind?>(
                    options: const {null: 'All', EntryKind.expense: 'Expenses', EntryKind.income: 'Income', EntryKind.transfer: 'Transfers'},
                    value: kind,
                    onChanged: (k) => _set(_f.copyWith(kinds: k == null ? {} : {k})),
                  ),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      WebSelect<String>(
                        label: 'Period',
                        items: periods,
                        value: _f.period == HistoryPeriod.custom ? 'custom' : _f.period.name,
                        onChanged: (v) => v == 'pick' ? _pickDays() : (v == 'custom' ? null : _set(_f.copyWith(period: HistoryPeriod.values.byName(v)))),
                      ),
                      WebSelect<String>(
                        label: 'Account',
                        items: {'': 'All accounts', for (final a in store.accounts.where((a) => !a.archived || _f.accountIds.contains(a.id))) a.id: a.name},
                        value: _f.accountIds.firstOrNull ?? '',
                        onChanged: (v) => _set(_f.copyWith(accountIds: v.isEmpty ? {} : {v})),
                      ),
                      WebSelect<String>(
                        label: 'Category',
                        items: cats,
                        value: _f.categoryIds.firstOrNull ?? '',
                        onChanged: (v) => _set(_f.copyWith(categoryIds: v.isEmpty ? {} : {v})),
                      ),
                    ],
                  ),
                ],
              ),
              if (query.isNotEmpty || _f.activeCount > 0) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (query.isNotEmpty) _Chip(label: 'Matching "$query"', onClear: () => widget.query.value = ''),
                    if (_f.activeCount > 0) _Chip(label: 'Clear filters', onClear: () => _set(const HistoryFilter())),
                  ],
                ),
              ],
              const SizedBox(height: 18),
              WebSplit(
                flex: 3,
                breakAt: 1000,
                main: WebCard(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      EntryTable(entries: list.take(_shown).toList(), empty: store.entries.isEmpty ? 'No entries yet.' : 'Nothing matches.'),
                      if (list.length > _shown)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Center(
                            child: WebButton(label: 'Show ${(list.length - _shown).clamp(0, _page)} more', onTap: () => setState(() => _shown += _page)),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(child: Text('${list.length} ${list.length == 1 ? 'entry' : 'entries'}', style: ts(13, 500, c.muted))),
                          Text(_f.periodLabel(now), style: ts(13, 500, c.muted)),
                        ],
                      ),
                    ],
                  ),
                ),
                side: WebCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('This view', style: ts(16, 700, c.text)),
                      const SizedBox(height: 14),
                      _Line('Income', amt(inn, '+'), c.pos),
                      _Line('Expenses', amt(out, '−'), c.text),
                      _Line('Moved between accounts', amt(moved), c.text),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Container(height: 1, color: c.border),
                      ),
                      _Line('Net', amt((inn - out).abs(), inn - out < 0 ? '−' : ''), inn - out < 0 ? c.warn : c.pos, bold: true),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, this.color, {this.bold = false});
  final String label;
  final String value;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: ts(14, bold ? 700 : 500, bold ? c.text : c.muted))),
          Text(value, style: ts(14, 700, color)),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onClear});
  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.accentTint,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onClear,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 10, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: ts(13, 700, c.link)),
              const SizedBox(width: 6),
              AppIcon(ms('close'), size: 15, color: c.link),
            ],
          ),
        ),
      ),
    );
  }
}
