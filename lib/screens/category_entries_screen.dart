import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'home_screen.dart' show EntryRow;

class CategoryEntriesScreen extends StatefulWidget {
  const CategoryEntriesScreen({super.key, required this.category, required this.start, required this.end, required this.rangeLabel});
  final Category category;
  final DateTime start;
  final DateTime end;
  final String rangeLabel;

  @override
  State<CategoryEntriesScreen> createState() => _CategoryEntriesScreenState();
}

class _CategoryEntriesScreenState extends State<CategoryEntriesScreen> {
  String? _only; // A sub-category id (or the main id for only it); null for all.

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final category = widget.category, start = widget.start, end = widget.end, rangeLabel = widget.rangeLabel;
    final sw = c.swatch(category.hue);
    final kind = category.isIncome ? EntryKind.income : EntryKind.expense;
    // A split payment counts here for the parts in this category, not its whole amount.
    bool inMain(String id) => store.mainCategory(id)?.id == category.id;
    double partOf(Entry e) => e.shares.where((p) => inMain(p.categoryId)).fold(0.0, (t, p) => t + p.amount);
    final all =
        store.entries.where((e) => e.kind == kind && e.shares.any((p) => inMain(p.categoryId)) && !e.date.isBefore(start) && e.date.isBefore(end)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final parts = <String, double>{};
    for (final e in all) {
      for (final p in e.shares.where((p) => inMain(p.categoryId))) {
        parts[p.categoryId] = (parts[p.categoryId] ?? 0) + p.amount;
      }
    }
    // A split payment gets a row for each part in this category, so Meat and Buns show separately under Food.
    final list = <(Entry, String?, double)>[
      for (final e in all)
        if (e.isSplit)
          for (final p in e.splits)
            if (_only == null ? inMain(p.categoryId) : p.categoryId == _only)
              (e, p.categoryId, p.amount)
            else if (_only == null || e.categoryId == _only)
              (e, null, e.amount),
    ];
    final total = list.fold<double>(0, (s, r) => s + r.$3);

    final lastMonth = DateTime(end.subtract(const Duration(days: 1)).year, end.subtract(const Duration(days: 1)).month);
    double counted(Entry e) => e.kind != kind ? 0 : (_only == null ? partOf(e) : e.amountIn(_only!));
    final trend = [
      for (var i = 5; i >= 0; i--)
        () {
          final m = DateTime(lastMonth.year, lastMonth.month - i);
          final next = DateTime(m.year, m.month + 1);
          final sum = store.entries.where((e) => !e.date.isBefore(m) && e.date.isBefore(next)).fold<double>(0, (t, e) => t + counted(e));
          return (m, sum);
        }(),
    ];

    List<double> runningTotal(DateTime m, {int? upToDay}) {
      final n = upToDay ?? DateUtils.getDaysInMonth(m.year, m.month);
      final perDay = List<double>.filled(n, 0);
      for (final e in store.entries.where((e) => counted(e) > 0)) {
        if (e.date.year == m.year && e.date.month == m.month && e.date.day <= n) perDay[e.date.day - 1] += counted(e);
      }
      for (var i = 1; i < n; i++) {
        perDay[i] += perDay[i - 1];
      }
      return perDay;
    }

    final rightNow = DateTime.now();
    final isCurrent = lastMonth.year == rightNow.year && lastMonth.month == rightNow.month;
    final curRun = runningTotal(lastMonth, upToDay: isCurrent ? rightNow.day : null);
    final prevRun = runningTotal(DateTime(lastMonth.year, lastMonth.month - 1));

    final days = <DateTime, List<(Entry, String?, double)>>{};
    for (final r in list) {
      days.putIfAbsent(DateTime(r.$1.date.year, r.$1.date.month, r.$1.date.day), () => []).add(r);
    }
    String day(DateTime d) => dayLabel(d, pattern: 'EEEE, d MMMM', otherYear: 'EEEE, d MMMM yyyy');

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const Spacer(),
              ],
            ),
            const SizedBox(height: 16),
            KaasiCard(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  IconTile(icon: category.icon, swatch: sw, size: 52, iconSize: 26, radius: 17),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name, style: ts(15, 700, c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(store.hideAmounts ? '••••' : store.money(total), style: ts(26, 800, c.text, spacing: -0.6)),
                        Text('$rangeLabel · ${list.length} ${list.length == 1 ? 'entry' : 'entries'}', style: ts(13, 500, c.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _TrendCard(
              months: trend,
              current: lastMonth,
              currentRun: curRun,
              previousRun: prevRun,
              monthOngoing: isCurrent,
              color: sw.fg,
              hide: store.hideAmounts,
              money: (v) => store.money(v),
              lessIsGood: !category.isIncome,
            ),
            if (parts.length > 1) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChipPill(
                    label: 'All · ${store.money(all.fold<double>(0, (s, e) => s + partOf(e)))}',
                    selected: _only == null,
                    onTap: () => setState(() => _only = null),
                  ),
                  for (final p in (parts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                    ChoiceChipPill(
                      label: '${p.key == category.id ? 'Just ${category.name}' : store.category(p.key)!.name} · ${store.money(p.value)}',
                      selected: _only == p.key,
                      onTap: () => setState(() => _only = p.key),
                    ),
                ],
              ),
            ],
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Center(child: Text('Nothing in ${category.name} for $rangeLabel.', style: ts(14, 500, c.muted))),
              ),
            for (final d in days.entries) ...[
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Row(
                  children: [
                    Expanded(child: Text(day(d.key), style: ts(13, 700, c.muted))),
                    if (!store.hideAmounts) Text(store.money(d.value.fold<double>(0, (s, r) => s + r.$3)), style: ts(13, 700, c.muted)),
                  ],
                ),
              ),
              KaasiCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                radius: 24,
                child: Column(
                  children: [for (final r in d.value) EntryRow(entry: r.$1, part: r.$2 == null ? null : r.$3, partCategoryId: r.$2)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrendCard extends StatefulWidget {
  const _TrendCard({
    required this.months,
    required this.current,
    required this.currentRun,
    required this.previousRun,
    required this.monthOngoing,
    required this.color,
    required this.hide,
    required this.money,
    required this.lessIsGood,
  });
  final List<(DateTime, double)> months;
  final DateTime current;
  final List<double> currentRun;
  final List<double> previousRun;
  final bool monthOngoing;
  final Color color;
  final bool hide;
  final String Function(double) money;

  final bool lessIsGood;

  @override
  State<_TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<_TrendCard> {
  bool _sixMonths = false;
  int? _pickedDay;
  int? _pickedMonth;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cur = widget.current;
    final prev = DateTime(cur.year, cur.month - 1);
    final curRun = widget.currentRun, prevRun = widget.previousRun;
    String monthName(DateTime d) => DateFormat('MMMM').format(d);
    String short(DateTime d) => DateFormat('MMM').format(d);

    // Compare on the same day of each month.
    final day = curRun.isEmpty ? 0 : curRun.length - 1;
    final nowV = curRun.isEmpty ? 0.0 : curRun[day];
    final thenV = prevRun.isEmpty ? 0.0 : prevRun[day.clamp(0, prevRun.length - 1)];
    final diff = nowV - thenV;
    final good = widget.lessIsGood ? diff < 0 : diff > 0;
    final pct = thenV == 0 ? null : (diff.abs() / thenV * 100).round();
    final by = widget.monthOngoing ? ' by ${day + 1} ${short(prev)}' : ' in ${monthName(prev)}';

    final String headline;
    if (widget.hide) {
      headline = 'Amounts are hidden.';
    } else if (thenV == 0 && nowV == 0) {
      headline = 'Nothing in ${monthName(prev)} or ${monthName(cur)}.';
    } else if (thenV == 0) {
      headline = '${widget.money(nowV)} so far, nothing$by.';
    } else if (diff.abs() < 0.5) {
      headline = 'The same as$by.';
    } else {
      headline = '${widget.money(diff.abs())} ${diff > 0 ? 'more' : 'less'} than$by${pct == null ? '' : ' ($pct%)'}';
    }
    final tone = widget.hide || thenV == 0 || diff.abs() < 0.5 ? c.muted : (good ? c.pos : c.warn);

    final String readLeft, readRight;
    if (_sixMonths) {
      final i = _pickedMonth ?? widget.months.length - 1;
      readLeft = DateFormat('MMMM yyyy').format(widget.months[i].$1);
      readRight = widget.hide ? '••••' : widget.money(widget.months[i].$2);
    } else {
      final d = _pickedDay ?? day;
      final a = d < curRun.length ? widget.money(curRun[d]) : '—';
      final b = d < prevRun.length ? widget.money(prevRun[d]) : '—';
      readLeft = 'By day ${d + 1}';
      readRight = widget.hide ? '••••' : '${short(cur)} $a  ·  ${short(prev)} $b';
    }

    Widget key(String label, {required bool dashed}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(
          size: const Size(18, 10),
          painter: _KeyPainter(color: dashed ? widget.color.withValues(alpha: 0.45) : widget.color, dashed: dashed),
        ),
        const SizedBox(width: 6),
        Text(label, style: ts(12, 600, c.muted)),
      ],
    );

    return KaasiCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (!widget.hide && thenV != 0 && diff.abs() >= 0.5) ...[
                AppIcon(ms(diff > 0 ? 'north_east' : 'south_west'), size: 16, color: tone),
                const SizedBox(width: 6),
              ],
              Expanded(child: Text(headline, style: ts(14, 700, tone))),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 220,
            child: Segmented<bool>(
              options: const {false: 'This month', true: '6 months'},
              value: _sixMonths,
              height: 32,
              fontSize: 12,
              onChanged: (v) => setState(() => _sixMonths = v),
            ),
          ),
          const SizedBox(height: 12),
          if (!_sixMonths) Wrap(spacing: 16, children: [key(monthName(cur), dashed: false), key(monthName(prev), dashed: true)]),
          if (!_sixMonths) const SizedBox(height: 8),
          SizedBox(
            height: 120,
            child: LayoutBuilder(
              builder: (context, box) {
                void pick(Offset p) => setState(() {
                  if (_sixMonths) {
                    _pickedMonth = (p.dx / (box.maxWidth / widget.months.length)).floor().clamp(0, widget.months.length - 1);
                  } else {
                    final span = curRun.length > prevRun.length ? curRun.length : prevRun.length;
                    final maxDay = span - 1;
                    _pickedDay = (p.dx / box.maxWidth * maxDay).round().clamp(0, maxDay);
                  }
                });
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => pick(d.localPosition),
                  onHorizontalDragUpdate: (d) => pick(d.localPosition),
                  child: CustomPaint(
                    size: Size(box.maxWidth, 120),
                    painter: _sixMonths
                        ? _LinePainter(
                            values: [for (final x in widget.months) x.$2],
                            selected: _pickedMonth ?? widget.months.length - 1,
                            color: widget.color,
                            grid: c.border,
                            surface: c.surface,
                          )
                        : _CompareLinePainter(
                            current: curRun,
                            previous: prevRun,
                            selected: _pickedDay ?? day,
                            color: widget.color,
                            grid: c.border,
                            surface: c.surface,
                          ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          if (_sixMonths)
            Row(
              children: [
                for (var i = 0; i < widget.months.length; i++)
                  Expanded(
                    child: Text(
                      short(widget.months[i].$1),
                      textAlign: TextAlign.center,
                      style: ts(
                        11,
                        i == (_pickedMonth ?? widget.months.length - 1) ? 800 : 600,
                        i == (_pickedMonth ?? widget.months.length - 1) ? c.text : c.muted,
                      ),
                    ),
                  ),
              ],
            )
          else
            Row(
              children: [
                Text('1', style: ts(11, 600, c.muted)),
                const Spacer(),
                Text('${curRun.length > prevRun.length ? curRun.length : prevRun.length}', style: ts(11, 600, c.muted)),
              ],
            ),
          const SizedBox(height: 10),
          Container(height: 1, color: c.border),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(readLeft, style: ts(13, 600, c.muted)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(readRight, textAlign: TextAlign.right, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 800, c.text)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CompareLinePainter extends CustomPainter {
  _CompareLinePainter({required this.current, required this.previous, required this.selected, required this.color, required this.grid, required this.surface});
  final List<double> current;
  final List<double> previous;
  final int selected;
  final Color color;
  final Color grid;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 10.0, bottom = 6.0, side = 6.0;
    final h = size.height - top - bottom;
    final w = size.width - side * 2;
    final span = current.length > previous.length ? current.length : previous.length;
    if (span == 0) return;
    final maxV = [...current, ...previous].fold<double>(0, (a, b) => b > a ? b : a);
    Offset at(int i, List<double> v) => Offset(side + (span == 1 ? 0 : i / (span - 1) * w), top + h - (maxV == 0 ? 0 : v[i] / maxV * h));

    canvas.drawLine(
      Offset(0, top + h),
      Offset(size.width, top + h),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );

    Path pathOf(List<double> v) {
      final p = Path()..moveTo(at(0, v).dx, at(0, v).dy);
      for (var i = 1; i < v.length; i++) {
        p.lineTo(at(i, v).dx, at(i, v).dy);
      }
      return p;
    }

    if (previous.isNotEmpty) {
      final light = Paint()
        ..color = color.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (final metric in pathOf(previous).computeMetrics()) {
        for (double d = 0; d < metric.length; d += 9) {
          canvas.drawPath(metric.extractPath(d, (d + 5).clamp(0, metric.length)), light);
        }
      }
    }

    if (current.isNotEmpty) {
      final line = pathOf(current);
      final fill = Path.from(line)
        ..lineTo(at(current.length - 1, current).dx, top + h)
        ..lineTo(at(0, current).dx, top + h)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(0, top, size.width, h)),
      );
      canvas.drawPath(
        line,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final x = side + (span == 1 ? 0 : selected / (span - 1) * w);
    canvas.drawLine(
      Offset(x, top),
      Offset(x, top + h),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );
    void dot(List<double> v, Color fill, double r) {
      if (selected >= v.length) return;
      final p = at(selected, v);
      canvas.drawCircle(p, r + 2, Paint()..color = surface);
      canvas.drawCircle(p, r, Paint()..color = fill);
    }

    dot(previous, color.withValues(alpha: 0.55), 4);
    dot(current, color, 5);
  }

  @override
  bool shouldRepaint(_CompareLinePainter old) => old.current != current || old.previous != previous || old.selected != selected || old.color != color;
}

class _KeyPainter extends CustomPainter {
  _KeyPainter({required this.color, required this.dashed});
  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    if (dashed) {
      canvas.drawLine(Offset(0, y), Offset(6, y), p);
      canvas.drawLine(Offset(11, y), Offset(size.width, y), p);
    } else {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_KeyPainter old) => old.color != color || old.dashed != dashed;
}

class _LinePainter extends CustomPainter {
  _LinePainter({required this.values, required this.selected, required this.color, required this.grid, required this.surface});
  final List<double> values;
  final int selected;
  final Color color;
  final Color grid;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 10.0, bottom = 8.0;
    final h = size.height - top - bottom;
    final maxV = values.fold<double>(0, (a, b) => b > a ? b : a);
    final step = size.width / values.length;
    Offset at(int i) => Offset(step * (i + 0.5), top + h - (maxV == 0 ? 0 : values[i] / maxV * h));

    canvas.drawLine(
      Offset(0, top + h),
      Offset(size.width, top + h),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );

    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i);
      final mid = (a.dx + b.dx) / 2;
      line.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(line)
      ..lineTo(at(values.length - 1).dx, top + h)
      ..lineTo(at(0).dx, top + h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(0, top, size.width, h)),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    final s = at(selected);
    canvas.drawLine(
      Offset(s.dx, top),
      Offset(s.dx, top + h),
      Paint()
        ..color = grid
        ..strokeWidth = 1,
    );

    for (var i = 0; i < values.length; i++) {
      final p = at(i);
      final big = i == selected;
      canvas.drawCircle(p, big ? 7 : 4.5, Paint()..color = surface);
      canvas.drawCircle(p, big ? 5 : 3, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values || old.selected != selected || old.color != color;
}
