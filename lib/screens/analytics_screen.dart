import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';
import '../widgets/insight_cards.dart';
import '../widgets/spending_tiles.dart';
import 'category_entries_screen.dart';
import 'home_screen.dart' show AccountsRow;
import 'shell.dart';

enum Period { week, month, year }

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  Period _period = Period.month;
  late DateTime _anchor = DateTime(DateTime.now().year, DateTime.now().month);

  (DateTime, DateTime) get _range {
    switch (_period) {
      case Period.week:
        final now = DateTime.now();
        final end = DateTime(now.year, now.month, now.day + 1);
        return (end.subtract(const Duration(days: 7)), end);
      case Period.month:
        return (DateTime(_anchor.year, _anchor.month), DateTime(_anchor.year, _anchor.month + 1));
      case Period.year:
        return (DateTime(_anchor.year), DateTime(_anchor.year + 1));
    }
  }

  String get _rangeLabel => switch (_period) {
    Period.week => 'Last 7 days',
    Period.month => DateFormat('MMM yyyy').format(_anchor),
    Period.year => '${_anchor.year}',
  };

  void _shift(int dir) => setState(() {
    _anchor = _period == Period.year ? DateTime(_anchor.year + dir, _anchor.month) : DateTime(_anchor.year, _anchor.month + dir);
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final (start, end) = _range;
    bool inRange(Entry e) => !e.date.isBefore(start) && e.date.isBefore(end);
    final spent = store.entries.where((e) => e.kind == EntryKind.expense && inRange(e)).fold<double>(0, (s, e) => s + e.amount);
    final income = store.entries.where((e) => e.kind == EntryKind.income && inRange(e)).fold<double>(0, (s, e) => s + e.amount);
    final byCat = <String, double>{};
    for (final e in store.entries.where((e) => e.kind == EntryKind.expense && inRange(e))) {
      for (final p in e.shares) {
        final main = store.mainCategory(p.categoryId)?.id;
        if (main != null) byCat[main] = (byCat[main] ?? 0) + p.amount;
      }
    }
    final cats = byCat.entries.map((t) => MapEntry(store.category(t.key)!, t.value)).toList()..sort((a, b) => b.value.compareTo(a.value));
    final saved = income - spent;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: navClearance),
        children: [
          const ScreenHeader(title: 'Analytics'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            // The switch gives way on narrow phones so the stepper fits.
            child: Row(
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 204),
                    child: Segmented<Period>(
                      options: const {Period.week: 'Week', Period.month: 'Month', Period.year: 'Year'},
                      value: _period,
                      height: 36,
                      fontSize: 13,
                      onChanged: (p) => setState(() => _period = p),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_period != Period.week)
                  Container(
                    height: 44,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _StepButton(icon: ms('chevron_left'), label: 'Previous', onTap: () => _shift(-1)),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 64),
                          child: Text(_rangeLabel, maxLines: 1, softWrap: false, textAlign: TextAlign.center, style: ts(13, 700, c.text)),
                        ),
                        _StepButton(icon: ms('chevron_right'), label: 'Next', onTap: () => _shift(1)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: KaasiCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: IntrinsicHeight(
                child: Row(
                  children: [
                    Expanded(
                      child: _Stat(label: 'Spent', value: store.money(spent), color: c.text, note: income > 0 ? '${(spent / income * 100).round()}% of income' : 'No income yet'),
                    ),
                    Container(width: 1, color: c.border, margin: const EdgeInsets.symmetric(horizontal: 16)),
                    Expanded(
                      child: _Stat(
                        label: 'Saved',
                        value: store.money(saved),
                        color: saved >= 0 ? c.pos : c.warn,
                        note: income > 0 ? '${(saved / income * 100).round()}% of income' : '—',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const AccountsRow(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: KaasiCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Where it went', style: ts(16, 700, c.text))),
                      Text(_rangeLabel, style: ts(12, 600, c.muted)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (cats.isEmpty)
                    Text('No spending in this period.', style: ts(14, 500, c.muted))
                  else
                    SpendingTiles(
                      cats: cats,
                      total: spent,
                      onOpen: (cat) => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => CategoryEntriesScreen(category: cat, start: start, end: end, rangeLabel: _rangeLabel),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _SixMonths(end: _period == Period.month ? _anchor : DateTime.now()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Your money habits', style: ts(20, 800, c.text, spacing: -0.4)),
                const SizedBox(height: 2),
                Text('Not tied to the period picked above', style: ts(12, 500, c.muted)),
              ],
            ),
          ),
          for (final card in const [SpendableCard(), SpendingFingerprintCard()])
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: KaasiCard(child: card),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color, required this.note});
  final String label;
  final String value;
  final Color color;
  final String note;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ts(13, 600, c.muted)),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: ts(26, 800, color, spacing: -0.8)),
        ),
        const SizedBox(height: 6),
        Text(note, style: ts(12, 600, c.muted)),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: SizedBox(
      width: 44,
      height: 44,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          type: MaterialType.transparency,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(child: AppIcon(icon, size: 16, color: context.c.text)),
          ),
        ),
      ),
    ),
  );
}

class _SixMonths extends StatefulWidget {
  const _SixMonths({required this.end});
  final DateTime end;

  @override
  State<_SixMonths> createState() => _SixMonthsState();
}

class _SixMonthsState extends State<_SixMonths> {
  int? _picked;

  @override
  void didUpdateWidget(_SixMonths old) {
    super.didUpdateWidget(old);
    if (old.end != widget.end) _picked = null;
  }

  static (double, double) _scale(double maxV) {
    if (maxV <= 0) return (1000, 500);
    final raw = maxV / 4;
    final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    final step = [1, 2, 2.5, 5, 10].map((m) => m * mag).firstWhere((s) => s >= raw);
    return ((maxV / step).ceil() * step, step);
  }

  static String _short(double v) {
    if (v == 0) return '0';
    if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(v % 1000000 == 0 ? 0 : 1)}M';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k';
    return v.toStringAsFixed(0);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final end = widget.end;
    final months = [for (var i = 5; i >= 0; i--) DateTime(end.year, end.month - i)];
    final data = [for (final m in months) (store.incomeIn(m), store.spentIn(m))];
    final maxV = data.fold<double>(0, (m, d) => math.max(m, math.max(d.$1, d.$2)));
    final (top, step) = _scale(maxV);
    final totalIn = data.fold<double>(0, (s, d) => s + d.$1);
    final totalOut = data.fold<double>(0, (s, d) => s + d.$2);
    final avgSaved = totalIn == 0 ? 0 : ((totalIn - totalOut) / totalIn * 100).round();
    final inColor = c.isDark ? const Color(0xFF22B07A) : const Color(0xFF12936D);
    final outColor = c.isDark ? const Color(0xFF5B9BF0) : c.accent;
    final sel = _picked ?? months.length - 1;
    final (selIn, selOut) = data[sel];

    const chartH = 150.0;
    const axisW = 34.0;
    final ticks = [for (var v = 0.0; v <= top + 0.5; v += step) v];

    Widget legend(Color col, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: ts(12, 600, c.muted)),
      ],
    );

    Widget bar(double v, Color col) => Flexible(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 16),
        height: v <= 0 ? 0 : math.max(3, v / top * chartH),
        decoration: BoxDecoration(
          color: col,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        ),
      ),
    );

    Widget detail(String label, String value, {Color? dot, Color? valueColor, int flex = 5}) => Expanded(
      flex: flex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (dot != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: dot, borderRadius: BorderRadius.circular(2)),
                ),
                const SizedBox(width: 5),
              ],
              Text(label, style: ts(12, 600, c.muted)),
            ],
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: ts(15, 800, valueColor ?? c.text)),
          ),
        ],
      ),
    );

    final saved = selIn - selOut;
    return KaasiCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text('Last 6 months', style: ts(16, 700, c.text))),
              Text('Avg saved $avgSaved%', style: ts(12, 600, c.muted)),
            ],
          ),
          const SizedBox(height: 10),
          Row(children: [legend(inColor, 'Income'), const SizedBox(width: 16), legend(outColor, 'Spent')]),
          const SizedBox(height: 14),
          SizedBox(
            height: chartH + 12,
            // Rows are 10px with the line in the middle, so bars start 5px up.
            child: Stack(
              children: [
                for (final v in ticks)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: v / top * chartH,
                    child: Row(
                      children: [
                        SizedBox(
                          width: axisW,
                          child: Text(_short(v), style: ts(10, 600, c.muted, height: 1)),
                        ),
                        Expanded(child: Container(height: 1, color: v == 0 ? c.track : c.border)),
                      ],
                    ),
                  ),
                Positioned.fill(
                  left: axisW,
                  bottom: 5,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < months.length; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == sel,
                            label: '${DateFormat('MMMM').format(months[i])}: income ${store.money(data[i].$1)}, spent ${store.money(data[i].$2)}',
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => setState(() => _picked = i),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                decoration: BoxDecoration(
                                  color: i == sel ? c.surface2 : null,
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                                ),
                                alignment: Alignment.bottomCenter,
                                child: AnimatedOpacity(
                                  duration: const Duration(milliseconds: 150),
                                  opacity: i == sel ? 1 : 0.55,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [bar(data[i].$1, inColor), const SizedBox(width: 2), bar(data[i].$2, outColor)],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(left: axisW),
            child: Row(
              children: [
                for (var i = 0; i < months.length; i++)
                  Expanded(
                    child: Text(DateFormat('MMM').format(months[i]), textAlign: TextAlign.center, style: ts(11, i == sel ? 800 : 600, i == sel ? c.text : c.muted)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: c.border),
          const SizedBox(height: 14),
          Text(DateFormat('MMMM yyyy').format(months[sel]), style: ts(13, 700, c.text)),
          const SizedBox(height: 10),
          Row(
            children: [
              detail('Income', store.money(selIn), dot: inColor),
              const SizedBox(width: 14),
              detail('Spent', store.money(selOut), dot: outColor),
              const SizedBox(width: 14),
              // A percentage needs less room than an amount.
              detail('Saved', selIn > 0 ? '${(saved / selIn * 100).round()}%' : '—', valueColor: saved >= 0 ? c.pos : c.warn, flex: 3),
            ],
          ),
        ],
      ),
    );
  }
}
