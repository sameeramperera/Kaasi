import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/history_filter.dart';
import '../../data/kaasi_store.dart';
import '../../data/models.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/insight_cards.dart';
import '../../widgets/spending_tiles.dart';
import 'web_kit.dart';
import 'web_overview.dart' show AccountLine;

enum _Span { week, month, year }

class WebAnalytics extends StatefulWidget {
  const WebAnalytics({super.key});

  @override
  State<WebAnalytics> createState() => _WebAnalyticsState();
}

class _WebAnalyticsState extends State<WebAnalytics> {
  _Span _span = _Span.month;

  DateTime _at = DateTime.now();

  (DateTime, DateTime) get _range {
    final d = DateTime(_at.year, _at.month, _at.day);
    final w = weekStartOf(d, context.read<KaasiStore>().weekStart);
    return switch (_span) {
      _Span.week => (w, DateTime(w.year, w.month, w.day + 7)),
      _Span.month => (DateTime(d.year, d.month), DateTime(d.year, d.month + 1)),
      _Span.year => (DateTime(d.year), DateTime(d.year + 1)),
    };
  }

  String get _label {
    final (a, b) = _range;
    return switch (_span) {
      _Span.week => '${DateFormat('d MMM').format(a)} – ${DateFormat('d MMM yyyy').format(b.subtract(const Duration(days: 1)))}',
      _Span.month => DateFormat('MMMM yyyy').format(a),
      _Span.year => '${a.year}',
    };
  }

  void _step(int dir) => setState(() {
    _at = switch (_span) {
      _Span.week => _at.add(Duration(days: 7 * dir)),
      _Span.month => DateTime(_at.year, _at.month + dir),
      _Span.year => DateTime(_at.year + dir, _at.month),
    };
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final now = DateTime.now();
    final (start, end) = _range;
    final inRange = store.entries.where((e) => !e.date.isBefore(start) && e.date.isBefore(end));
    double sum(EntryKind k) => inRange.where((e) => e.kind == k).fold(0, (s, e) => s + e.amount);
    final inn = sum(EntryKind.income), out = sum(EntryKind.expense), saved = inn - out;
    // Days so far: the whole period, or up to today if it isn't over.
    final days = math.max(1, (now.isBefore(end) ? DateTime(now.year, now.month, now.day + 1) : end).difference(start).inDays);
    final byCat = <String, double>{};
    for (final e in inRange.where((e) => e.kind == EntryKind.expense)) {
      for (final p in e.shares) {
        final id = store.mainCategory(p.categoryId)?.id;
        if (id != null) byCat[id] = (byCat[id] ?? 0) + p.amount;
      }
    }
    final spending = byCat.entries.map((t) => MapEntry(store.category(t.key)!, t.value)).toList()..sort((a, b) => b.value.compareTo(a.value));
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    String share(double v) => inn > 0 ? '${(v / inn * 100).round()}% of income' : 'No income';
    final chartEnd = _span == _Span.year ? DateTime(start.year, 12) : DateTime(start.year, start.month);
    final months = monthsUpTo(store, chartEnd, count: _span == _Span.year ? 12 : 6);
    final avgSaved = () {
      final withIncome = months.where((m) => m.$2 > 0);
      if (withIncome.isEmpty) return null;
      return (withIncome.fold<double>(0, (s, m) => s + (m.$2 - m.$3) / m.$2) / withIncome.length * 100).round();
    }();
    final atNow = !end.isBefore(DateTime(now.year, now.month, now.day + 1)) && !start.isAfter(now);

    return WebPage(
      title: 'Analytics',
      subtitle: _label,
      actions: [
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Earlier',
                onPressed: () => _step(-1),
                icon: AppIcon(ms('chevron_left'), size: 18, color: c.text),
              ),
              AppIcon(ms('calendar_today'), size: 15, color: c.muted),
              const SizedBox(width: 8),
              Text(_label, style: ts(14, 700, c.text)),
              IconButton(
                tooltip: 'Later',
                onPressed: atNow ? null : () => _step(1),
                icon: AppIcon(ms('chevron_right'), size: 18, color: atNow ? c.track : c.text),
              ),
            ],
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: WebTabs<_Span>(
              options: const {_Span.week: 'Week', _Span.month: 'Month', _Span.year: 'Year'},
              value: _span,
              onChanged: (s) => setState(() {
                _span = s;
                _at = DateTime.now();
              }),
            ),
          ),
          const SizedBox(height: 18),
          WebGrid(
            minWidth: 200,
            children: [
              StatCard(label: 'Income', value: amt(inn), note: _label, color: c.pos),
              StatCard(label: 'Spent', value: amt(out), note: share(out)),
              StatCard(
                label: 'Saved',
                value: store.hideAmounts ? '••••' : '${saved < 0 ? '−' : ''}${store.money(saved.abs())}',
                note: share(saved),
                color: saved < 0 ? c.warn : null,
              ),
              StatCard(label: 'Daily average', value: amt(out / days), note: 'spent over $days ${days == 1 ? 'day' : 'days'}'),
            ],
          ),
          const SizedBox(height: 16),
          WebCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Accounts', style: ts(16, 700, c.text)),
                const SizedBox(height: 8),
                WebGrid(minWidth: 260, gap: 8, children: [for (final a in store.moneyAccounts) AccountLine(account: a)]),
              ],
            ),
          ),
          const SizedBox(height: 16),
          WebSplit(
            flex: 3,
            equal: true,
            main: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Income and spending', style: ts(16, 700, c.text))),
                      const FlowLegend(),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FlowChart(months: months),
                  if (avgSaved != null) ...[const SizedBox(height: 14), Text('Average saved over these ${months.length} months: $avgSaved%', style: ts(13, 500, c.muted))],
                ],
              ),
            ),
            side: WebCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CardTitle('Where it went', trailing: _label),
                  const SizedBox(height: 16),
                  spending.isEmpty
                      ? Text('No spending in this period.', style: ts(14, 500, c.muted))
                      : SpendingTiles(cats: spending, total: out, onOpen: (cat) => WebNav.of(context).showCategory(cat.id, start, end.subtract(const Duration(days: 1)))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text('Your money habits', style: ts(20, 800, c.text, spacing: -0.4)),
          Text('Not tied to the period picked above', style: ts(13, 500, c.muted)),
          const SizedBox(height: 12),
          const WebSplit(
            main: WebCard(child: SpendableCard()),
            side: WebCard(child: SpendingFingerprintCard()),
          ),
          const SizedBox(height: 16),
          WebCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Month by month', style: ts(16, 700, c.text)),
                const SizedBox(height: 12),
                _MonthRow(cells: const ['Month', 'Income', 'Spent', 'Saved'], header: true),
                for (var i = months.length - 1; i >= 0; i--)
                  () {
                    final m = DateTime(chartEnd.year, chartEnd.month - (months.length - 1 - i));
                    final (_, mi, mo) = months[i];
                    final ms = mi - mo;
                    return _MonthRow(
                      cells: [DateFormat('MMM yyyy').format(m), amt(mi), amt(mo), store.hideAmounts ? '••••' : '${ms < 0 ? '−' : ''}${store.money(ms.abs())}'],
                      savedColor: ms < 0 ? c.warn : c.pos,
                    );
                  }(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({required this.cells, this.header = false, this.savedColor});
  final List<String> cells;
  final bool header;
  final Color? savedColor;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    TextStyle style(int i) => header ? ts(12, 700, c.muted) : (i == 0 ? ts(14, 700, c.text) : (i == 3 ? ts(14, 700, savedColor ?? c.text) : ts(14, 500, c.text)));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              child: Text(cells[i], textAlign: i == 0 ? TextAlign.left : TextAlign.right, style: style(i)),
            ),
        ],
      ),
    );
  }
}
