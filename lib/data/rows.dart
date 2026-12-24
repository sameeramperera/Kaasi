import 'dart:convert';

import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import 'models.dart';

/// Converts models to plain rows for the database and JSON, and back.
abstract final class Rows {
  static String iconName(String path) => iconKey(path);
  static int? _ms(DateTime? d) => d?.millisecondsSinceEpoch;
  static DateTime? _date(Object? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch((v as num).toInt());
  static Hue _hue(Object? v) => Hue.parse(v);
  static int? _int(Object? v) => (v as num?)?.toInt();

  static Map<String, Object?> account(Account a, int position) => {
    'id': a.id,
    'name': a.name,
    'subtitle': a.subtitle,
    'icon': iconName(a.icon),
    'hue': a.hue.name,
    'grp': a.group.name,
    'balance': a.balance,
    'due_day': a.dueDay,
    'is_loan': a.isLoan ? 1 : 0,
    'since': _ms(a.since),
    'last_paid': _ms(a.lastPaid),
    'due_date': _ms(a.dueDate),
    'position': position,
    'archived': a.archived ? 1 : 0,
    'savings': a.savings ? 1 : 0,
    'note': a.note,
  };

  static Account toAccount(Map<String, Object?> r) =>
      Account(
          id: r['id'] as String,
          name: r['name'] as String,
          subtitle: r['subtitle'] as String,
          icon: ms(r['icon'] as String),
          hue: _hue(r['hue']),
          group: AccountGroup.values.firstWhere((g) => g.name == r['grp'], orElse: () => AccountGroup.cash),
          balance: (r['balance'] as num).toDouble(),
          dueDay: _int(r['due_day']),
          isLoan: r['is_loan'] == 1,
        )
        ..since = _date(r['since'])
        ..lastPaid = _date(r['last_paid'])
        ..dueDate = _date(r['due_date'])
        ..archived = r['archived'] == 1
        ..savings = r['savings'] == 1
        ..note = r['note'] as String? ?? '';

  static Map<String, Object?> entry(Entry e) => {
    'id': e.id,
    'kind': e.kind.name,
    'amount': e.amount,
    'date': _ms(e.date),
    'account_id': e.accountId,
    'to_account_id': e.toAccountId,
    'to_goal_id': e.toGoalId,
    'category_id': e.categoryId,
    'title': e.title,
    'note': e.note,
    'auto': e.auto ? 1 : 0,
    'splits': e.isSplit ? jsonEncode([for (final p in e.splits) p.toJson()]) : null,
  };

  static Entry toEntry(Map<String, Object?> r) => Entry(
    id: r['id'] as String,
    kind: EntryKind.values.firstWhere((k) => k.name == r['kind'], orElse: () => EntryKind.expense),
    amount: (r['amount'] as num).toDouble(),
    date: _date(r['date'])!,
    accountId: r['account_id'] as String,
    toAccountId: r['to_account_id'] as String?,
    toGoalId: r['to_goal_id'] as String?,
    categoryId: r['category_id'] as String?,
    title: r['title'] as String,
    note: r['note'] as String,
    auto: r['auto'] == 1,
    splits: _splits(r['splits']),
  );

  static List<CategoryShare> _splits(Object? raw) {
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      if (j is! List) return const [];
      return tidyShares(j.map(CategoryShare.fromJson).whereType<CategoryShare>());
    } catch (_) {
      return const [];
    }
  }

  static Map<String, Object?> category(Category c) => {
    'id': c.id,
    'name': c.name,
    'icon': iconName(c.icon),
    'hue': c.hue.name,
    'income': c.isIncome ? 1 : 0,
    'parent_id': c.parentId,
    'archived': c.archived ? 1 : 0,
    'deleted': c.deleted ? 1 : 0,
  };

  static Category toCategory(Map<String, Object?> r) => Category(
    id: r['id'] as String,
    name: r['name'] as String,
    icon: ms(r['icon'] as String),
    hue: _hue(r['hue']),
    isIncome: r['income'] == 1,
    parentId: r['parent_id'] as String?,
    archived: r['archived'] == 1,
    deleted: r['deleted'] == 1,
  );

  static Map<String, Object?> detection(Detection d) => {
    'id': d.id,
    'merchant': d.merchant,
    'amount': d.amount,
    'income': d.isIncome ? 1 : 0,
    'source': d.source,
    'account_id': d.accountId,
    'at': _ms(d.at),
    'text': d.text,
    'category_id': d.suggestedCategoryId,
    'reason': d.reason,
    'to_account_id': d.toAccountId,
    'category_ids': d.suggestedCategoryIds.length > 1 ? jsonEncode(d.suggestedCategoryIds) : null,
  };

  static Detection toDetection(Map<String, Object?> r) => Detection(
    id: r['id'] as String,
    merchant: r['merchant'] as String,
    amount: (r['amount'] as num).toDouble(),
    isIncome: r['income'] == 1,
    source: r['source'] as String,
    accountId: r['account_id'] as String,
    at: _date(r['at'])!,
    text: r['text'] as String,
    suggestedCategoryId: r['category_id'] as String?,
    reason: r['reason'] as String?,
    toAccountId: r['to_account_id'] as String?,
    suggestedCategoryIds: _ids(r['category_ids']),
  );

  static List<String> _ids(Object? raw) {
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final j = jsonDecode(raw);
      return j is List
          ? [
              for (final x in j)
                if (x is String) x,
            ]
          : const [];
    } catch (_) {
      return const [];
    }
  }
}
