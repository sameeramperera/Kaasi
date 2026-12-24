import 'package:intl/intl.dart';

import 'kaasi_store.dart';
import 'models.dart';

/// Entries as CSV, oldest first, money out negative.
String entriesCsv(KaasiStore store, List<Entry> list) {
  String q(String s) => '"${s.replaceAll('"', '""')}"';
  String acct(String? id) => store.accounts.where((a) => a.id == id).firstOrNull?.name ?? '';
  String cat(String? id) {
    final c = store.category(id);
    if (c == null) return '';
    final main = c.isSub ? store.category(c.parentId) : null;
    return main == null ? c.name : '${main.name} › ${c.name}';
  }

  final rows = [
    'Date,Time,Type,Description,Category,Account,To account,Amount,Currency,Note',
    for (final e in [...list]..sort((a, b) => a.date.compareTo(b.date)))
      [
        DateFormat('yyyy-MM-dd').format(e.date),
        DateFormat('HH:mm').format(e.date),
        switch (e.kind) {
          EntryKind.balanceFix => 'balance fix',
          _ => e.kind.name,
        },
        q(e.title),
        q(e.isSplit ? e.splits.map((p) => '${cat(p.categoryId)} ${p.amount.toStringAsFixed(2)}').join(' + ') : cat(e.categoryId)),
        q(acct(e.accountId)),
        q(e.toGoalId != null ? (store.transferTarget(e) ?? '') : acct(e.toAccountId)),
        (e.kind == EntryKind.expense ? -e.amount : e.amount).toStringAsFixed(2),
        store.currency.code,
        q(e.note),
      ].join(','),
  ];
  return '${rows.join('\r\n')}\r\n';
}
