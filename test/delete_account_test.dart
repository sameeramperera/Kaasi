import 'package:flutter_test/flutter_test.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  KaasiStore fresh() {
    final s = KaasiStore()
      ..accounts.clear()
      ..entries.clear()
      ..detections.clear();
    s.accounts.addAll([
      Account(id: 'cash', name: 'Cash', subtitle: '', icon: ms('payments'), hue: Hue.gray, group: AccountGroup.cash, balance: 0),
      Account(id: 'bank', name: 'Bank', subtitle: '', icon: ms('account_balance'), hue: Hue.blue, group: AccountGroup.bank, balance: 500),
    ]);
    return s;
  }

  test('an account no entry uses can be deleted, balance and all', () {
    final s = fresh();
    expect(s.deleteProblem('bank'), isNull);
    s.deleteAccount('bank');
    expect(s.accounts.map((a) => a.id), ['cash']);
  });

  test('an account with entries, even only as a transfer target, can only be archived', () {
    final s = fresh();
    s.addEntry(kind: EntryKind.transfer, amount: 100, accountId: 'cash', toAccountId: 'bank');
    expect(s.deleteProblem('bank'), contains('1 entry uses it'));
    s.deleteAccount('bank');
    expect(s.accounts.length, 2);
  });

  test('a payment waiting in Review keeps its account', () {
    final s = fresh();
    s.detections.add(Detection(id: 'd', merchant: 'Shop', amount: 10, isIncome: false, source: 'Bank', accountId: 'bank', at: DateTime(2026)));
    expect(s.deleteProblem('bank'), contains('Review'));
  });

  test('the last account in use stays', () {
    final s = fresh();
    s.deleteAccount('bank');
    expect(s.deleteProblem('cash'), 'Keep at least one account in use.');
  });
}
