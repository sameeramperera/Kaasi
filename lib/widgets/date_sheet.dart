import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';

import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

/// Weeks start on the day chosen in Settings; days after [last] cannot be picked.
Future<DateTime?> showKaasiDatePicker(BuildContext context, {required DateTime initial, required DateTime last, String? title}) {
  var weekStart = DateTime.monday;
  try {
    weekStart = Provider.of<KaasiStore>(context, listen: false).weekStart;
  } on ProviderNotFoundException {
    // Tests without a store.
  }
  return showKaasiSheet<DateTime>(context, (_) => _Calendar(initial: initial, last: last, title: title, weekStart: weekStart));
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class _Calendar extends StatefulWidget {
  const _Calendar({required this.initial, required this.last, this.title, this.weekStart = DateTime.monday});
  final int weekStart;
  final DateTime initial;
  final DateTime last;
  final String? title;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  static final _first = DateTime(2000);
  late DateTime _picked = _day(widget.initial);
  late final DateTime _last = _day(widget.last);
  late final int _pages = _index(DateTime(_last.year, _last.month)) + 1;
  late PageController _pager = PageController(initialPage: _index(_picked));
  late int _page = _index(_picked);
  _View _view = _View.days;
  late int _gridYear = _picked.year; // The year the month grid shows.

  int get _blockStart => _first.year + ((_gridYear - _first.year) ~/ 12) * 12;

  int _index(DateTime d) => (d.year - _first.year) * 12 + d.month - 1;
  DateTime _monthAt(int i) => DateTime(_first.year, i + 1);

  void _goTo(int page) => _pager.animateToPage(page.clamp(0, _pages - 1), duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  void _showDays(int page) {
    final old = _pager;
    setState(() {
      _view = _View.days;
      _page = page.clamp(0, _pages - 1);
      _pager = PageController(initialPage: _page);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  void _select(DateTime d) {
    if (_view != _View.days) {
      _picked = d;
      return _showDays(_index(d));
    }
    setState(() => _picked = d);
    if (_index(d) != _page) _goTo(_index(d));
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final today = _day(DateTime.now());
    final month = _monthAt(_page);

    Widget round(String icon, String label, bool enabled, VoidCallback onTap) => Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Material(
        color: c.surface2,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: AppIcon(ms(icon), size: 18, color: enabled ? c.text : c.muted.withValues(alpha: 0.35))),
          ),
        ),
      ),
    );

    final recent = [for (var i = 0; i < 5; i++) today.subtract(Duration(days: i))];
    String chipLabel(DateTime d) => dayLabel(d, pattern: 'EEE d');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title == null ? DateFormat('EEEE').format(_picked) : '${widget.title} · ${DateFormat('EEEE').format(_picked)}', style: ts(14, 600, c.muted)),
        Text(DateFormat(_picked.year == today.year ? 'd MMMM' : 'd MMMM yyyy').format(_picked), style: ts(28, 800, c.text, spacing: -0.6)),
        const SizedBox(height: 14),
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final d in recent) ...[ChoiceChipPill(label: chipLabel(d), selected: d == _picked, onTap: () => _select(d)), const SizedBox(width: 8)],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            round(
              'chevron_left',
              switch (_view) {
                _View.days => 'Previous month',
                _View.months => 'Previous year',
                _View.years => 'Earlier years',
              },
              switch (_view) {
                _View.days => _page > 0,
                _View.months => _gridYear > _first.year,
                _View.years => _blockStart > _first.year,
              },
              () {
                switch (_view) {
                  case _View.days:
                    _goTo(_page - 1);
                  case _View.months:
                    setState(() => _gridYear--);
                  case _View.years:
                    setState(() => _gridYear -= 12);
                }
              },
            ),
            Expanded(
              child: Semantics(
                button: true,
                label: switch (_view) {
                  _View.days => 'Choose month',
                  _View.months => 'Choose year',
                  _View.years => 'Back to days',
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => switch (_view) {
                    _View.days => setState(() {
                      _view = _View.months;
                      _gridYear = month.year;
                    }),
                    _View.months => setState(() => _view = _View.years),
                    _View.years => _showDays(_page),
                  },
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(switch (_view) {
                          _View.days => DateFormat('MMMM yyyy').format(month),
                          _View.months => '$_gridYear',
                          _View.years => '$_blockStart – ${_blockStart + 11}',
                        }, style: ts(16, 800, c.text)),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _view == _View.years ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: AppIcon(ms('keyboard_arrow_down'), size: 20, color: c.link),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            round(
              'chevron_right',
              switch (_view) {
                _View.days => 'Next month',
                _View.months => 'Next year',
                _View.years => 'Later years',
              },
              switch (_view) {
                _View.days => _page < _pages - 1,
                _View.months => _gridYear < _last.year,
                _View.years => _blockStart + 12 <= _last.year,
              },
              () {
                switch (_view) {
                  case _View.days:
                    _goTo(_page + 1);
                  case _View.months:
                    setState(() => _gridYear++);
                  case _View.years:
                    setState(() => _gridYear += 12);
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (_, box) => AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            height: _gridHeight(box.maxWidth),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: switch (_view) {
                _View.days => _dayPages(c, today),
                _View.months => _monthGrid(c),
                _View.years => _yearGrid(c),
              },
            ),
          ),
        ),
        const SizedBox(height: 16),
        PillButton(label: 'Done', onTap: () => Navigator.of(context).pop(_picked)),
      ],
    );
  }

  static const _weekdayRow = 18.0, _weekdayGap = 6.0, _dayAspect = 1.15, _tileAspect = 1.9, _tileGap = 8.0;

  int _lead(DateTime month) => (month.weekday - widget.weekStart + 7) % 7;

  double _gridHeight(double width) {
    if (_view != _View.days) {
      final tile = (width - 2 * _tileGap) / 3 / _tileAspect;
      return 4 * tile + 3 * _tileGap;
    }
    final m = _monthAt(_page);
    final weeks = ((_lead(m) + DateUtils.getDaysInMonth(m.year, m.month)) / 7).ceil();
    return _weekdayRow + _weekdayGap + weeks * (width / 7 / _dayAspect);
  }

  Widget _dayPages(KaasiColors c, DateTime today) {
    return Column(
      key: const ValueKey('days'),
      children: [
        SizedBox(
          height: _weekdayRow,
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Builder(
                  builder: (_) {
                    final day = (widget.weekStart - 1 + i) % 7 + 1;
                    final weekend = day == DateTime.saturday || day == DateTime.sunday;
                    return Expanded(
                      child: Text('MTWTFSS'[day - 1], textAlign: TextAlign.center, style: ts(12, 700, weekend ? c.muted.withValues(alpha: 0.7) : c.muted)),
                    );
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: _weekdayGap),
        Expanded(
          child: PageView.builder(
            controller: _pager,
            itemCount: _pages,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) {
              final m = _monthAt(i);
              final lead = _lead(m); // Blanks before the 1st.
              final days = DateUtils.getDaysInMonth(m.year, m.month);
              return GridView.count(
                crossAxisCount: 7,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: _dayAspect,
                children: [for (var b = 0; b < lead; b++) const SizedBox(), for (var n = 1; n <= days; n++) _dayCell(c, DateTime(m.year, m.month, n), today)],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _dayCell(KaasiColors c, DateTime d, DateTime today) {
    final on = d == _picked;
    final isToday = d == today;
    final ok = !d.isAfter(_last);
    return Semantics(
      button: true,
      enabled: ok,
      selected: on,
      label: DateFormat('EEEE d MMMM yyyy').format(d),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: ok ? () => setState(() => _picked = d) : null,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: on ? c.accent : (isToday ? c.accentTint : Colors.transparent), shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text('${d.day}', style: ts(15, on || isToday ? 800 : 600, on ? Colors.white : (!ok ? c.muted.withValues(alpha: 0.3) : (isToday ? c.link : c.text)))),
          ),
        ),
      ),
    );
  }

  Widget _monthGrid(KaasiColors c) {
    return GridView.count(
      key: const ValueKey('months'),
      crossAxisCount: 3,
      mainAxisSpacing: _tileGap,
      crossAxisSpacing: _tileGap,
      childAspectRatio: _tileAspect,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var m = 1; m <= 12; m++)
          Builder(
            builder: (_) {
              final d = DateTime(_gridYear, m);
              final ok = !d.isAfter(DateTime(_last.year, _last.month));
              final here = _gridYear == _monthAt(_page).year && m == _monthAt(_page).month;
              return Material(
                color: here ? c.accent : c.surface2,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: ok ? () => _showDays(_index(d)) : null,
                  child: Center(child: Text(DateFormat('MMM').format(d), style: ts(15, 700, here ? Colors.white : (ok ? c.text : c.muted.withValues(alpha: 0.35))))),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _yearGrid(KaasiColors c) {
    return GridView.count(
      key: ValueKey('years$_blockStart'),
      crossAxisCount: 3,
      mainAxisSpacing: _tileGap,
      crossAxisSpacing: _tileGap,
      childAspectRatio: _tileAspect,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (var y = _blockStart; y < _blockStart + 12; y++)
          Builder(
            builder: (_) {
              final ok = y <= _last.year;
              final here = y == _monthAt(_page).year;
              return Material(
                color: here ? c.accent : c.surface2,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: ok
                      ? () => setState(() {
                          _gridYear = y;
                          _view = _View.months;
                        })
                      : null,
                  child: Center(child: Text('$y', style: ts(15, 700, here ? Colors.white : (ok ? c.text : c.muted.withValues(alpha: 0.35))))),
                ),
              );
            },
          ),
      ],
    );
  }
}

enum _View { days, months, years }
