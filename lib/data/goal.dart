import '../theme/kaasi_theme.dart';

/// Money put towards a goal; negative when taken back out.
class GoalSaving {
  const GoalSaving({required this.id, required this.date, required this.amount, this.note = ''});
  final String id;
  final DateTime date;
  final double amount;
  final String note;

  Map<String, Object?> toJson() => {'id': id, 'date': date.millisecondsSinceEpoch, 'amount': amount, if (note.isNotEmpty) 'note': note};

  static GoalSaving? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['date'] is! num || j['amount'] is! num) return null;
    return GoalSaving(
      id: j['id'] as String,
      date: DateTime.fromMillisecondsSinceEpoch((j['date'] as num).toInt()),
      amount: (j['amount'] as num).toDouble(),
      note: j['note'] as String? ?? '',
    );
  }
}

/// Something to save up for: a target, an optional date, and what has been put aside so far.
/// Savings here are a tally; they don't move money between accounts.
class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.icon,
    required this.hue,
    required this.target,
    this.targetDate,
    this.note = '',
    this.savings = const [],
  });

  final String id;
  final String name;
  final String icon;
  final Hue hue;
  final double target;
  final DateTime? targetDate;
  final String note;
  final List<GoalSaving> savings;

  double get saved => savings.fold(0.0, (t, s) => t + s.amount);

  double get remaining => (target - saved).clamp(0, double.infinity);

  /// 0 to 1.
  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);

  bool get isDone => target > 0 && saved >= target;

  /// What to put away each month to reach [target] by [targetDate]; null with no date, or once done or past due.
  double? monthlyNeeded(DateTime today) {
    final d = targetDate;
    if (d == null || isDone) return null;
    final months = (d.year - today.year) * 12 + d.month - today.month + (d.day >= today.day ? 0 : -1);
    if (d.isBefore(today)) return null;
    return remaining / (months < 1 ? 1 : months);
  }

  Goal copyWith({
    String? name,
    String? icon,
    Hue? hue,
    double? target,
    DateTime? targetDate,
    bool clearDate = false,
    String? note,
    List<GoalSaving>? savings,
  }) => Goal(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    hue: hue ?? this.hue,
    target: target ?? this.target,
    targetDate: clearDate ? null : (targetDate ?? this.targetDate),
    note: note ?? this.note,
    savings: savings ?? this.savings,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'hue': hue.name,
    'target': target,
    if (targetDate != null) 'date': targetDate!.millisecondsSinceEpoch,
    if (note.isNotEmpty) 'note': note,
    if (savings.isNotEmpty) 'savings': [for (final s in savings) s.toJson()],
  };

  static Goal? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['name'] is! String || j['target'] is! num) return null;
    return Goal(
      id: j['id'] as String,
      name: j['name'] as String,
      icon: j['icon'] as String? ?? 'savings',
      hue: Hue.parse(j['hue']),
      target: (j['target'] as num).toDouble(),
      targetDate: j['date'] is num ? DateTime.fromMillisecondsSinceEpoch((j['date'] as num).toInt()) : null,
      note: j['note'] as String? ?? '',
      savings: j['savings'] is List ? [for (final s in j['savings'] as List) ?GoalSaving.fromJson(s)] : const [],
    );
  }
}
