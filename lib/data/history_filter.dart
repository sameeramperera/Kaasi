import 'package:intl/intl.dart';

import 'models.dart';

DateTime weekStartOf(DateTime day, int weekStart) => DateTime(day.year, day.month, day.day - (day.weekday - weekStart + 7) % 7);

enum HistoryPeriod { all, thisWeek, thisMonth, lastMonth, last3Months, thisYear, lastYear, custom }

/// An empty set means any.
class HistoryFilter {
  const HistoryFilter({this.period = HistoryPeriod.all, this.from, this.to, this.kinds = const {}, this.categoryIds = const {}, this.accountIds = const {}});

  final HistoryPeriod period;

  /// Both days included.
  final DateTime? from;
  final DateTime? to;

  final Set<EntryKind> kinds;

  /// Main categories include their sub-categories.
  final Set<String> categoryIds;

  final Set<String> accountIds;

  int get activeCount =>
      (period != HistoryPeriod.all ? 1 : 0) + (kinds.isNotEmpty ? 1 : 0) + (categoryIds.isNotEmpty ? 1 : 0) + (accountIds.isNotEmpty ? 1 : 0);

  HistoryFilter copyWith({HistoryPeriod? period, DateTime? from, DateTime? to, Set<EntryKind>? kinds, Set<String>? categoryIds, Set<String>? accountIds}) =>
      HistoryFilter(
        period: period ?? this.period,
        from: from ?? this.from,
        to: to ?? this.to,
        kinds: kinds ?? this.kinds,
        categoryIds: categoryIds ?? this.categoryIds,
        accountIds: accountIds ?? this.accountIds,
      );

  /// Start (included) and end (excluded), or null for all time.
  (DateTime, DateTime)? range(DateTime now, {int weekStart = DateTime.monday}) {
    final today = DateTime(now.year, now.month, now.day);
    final week = weekStartOf(today, weekStart);
    return switch (period) {
      HistoryPeriod.all => null,
      HistoryPeriod.thisWeek => (week, DateTime(week.year, week.month, week.day + 7)),
      HistoryPeriod.thisMonth => (DateTime(now.year, now.month), DateTime(now.year, now.month + 1)),
      HistoryPeriod.lastMonth => (DateTime(now.year, now.month - 1), DateTime(now.year, now.month)),
      HistoryPeriod.last3Months => (DateTime(now.year, now.month - 2), DateTime(now.year, now.month + 1)),
      HistoryPeriod.thisYear => (DateTime(now.year), DateTime(now.year + 1)),
      HistoryPeriod.lastYear => (DateTime(now.year - 1), DateTime(now.year)),
      HistoryPeriod.custom => (_day(from ?? today), _day(to ?? today).add(const Duration(days: 1))),
    };
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  String periodLabel(DateTime now) => switch (period) {
    HistoryPeriod.all => 'All time',
    HistoryPeriod.thisWeek => 'This week',
    HistoryPeriod.thisMonth => 'This month',
    HistoryPeriod.lastMonth => 'Last month',
    HistoryPeriod.last3Months => 'Last 3 months',
    HistoryPeriod.thisYear => 'This year',
    HistoryPeriod.lastYear => 'Last year',
    HistoryPeriod.custom => rangeLabel(from ?? now, to ?? now, now),
  };

  static String rangeLabel(DateTime a, DateTime b, DateTime now) {
    final year = a.year != now.year || b.year != now.year;
    String full(DateTime d) => DateFormat(year ? 'd MMM yyyy' : 'd MMM').format(d);
    if (_day(a) == _day(b)) return full(a);
    if (a.year == b.year && a.month == b.month) return '${a.day} – ${full(b)}';
    if (a.year == b.year) return '${DateFormat('d MMM').format(a)} – ${full(b)}';
    return '${DateFormat('d MMM yyyy').format(a)} – ${DateFormat('d MMM yyyy').format(b)}';
  }

  bool matches(Entry e, String? Function(String id) parentOf, DateTime now, {int weekStart = DateTime.monday}) {
    final r = range(now, weekStart: weekStart);
    if (r != null && (e.date.isBefore(r.$1) || !e.date.isBefore(r.$2))) return false;
    if (kinds.isNotEmpty && !kinds.contains(e.kind)) return false;
    if (categoryIds.isNotEmpty) {
      if (!e.shares.any((p) => categoryIds.contains(p.categoryId) || categoryIds.contains(parentOf(p.categoryId)))) return false;
    }
    if (accountIds.isNotEmpty && !(accountIds.contains(e.accountId) || accountIds.contains(e.toAccountId))) return false;
    return true;
  }
}
