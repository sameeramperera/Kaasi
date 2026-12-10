import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/capture_rules.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/message_template.dart';
import 'package:kaasi/screens/templates_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

const card = 'USD 1,750.00 debited from AC **1234 via POS at Corner Cafe 61200958';

Map<String, Object?> notice(String id, String text) => {'id': id, 'app': 'Bank', 'title': '', 'text': text, 'time': DateTime(2026, 12, 8).millisecondsSinceEpoch};

void main() {
  test('masked numbers are found, and a link matches its number but not an amount', () {
    expect(maskedNumbers('Card xx4821 used. A/C ...7788, ending in 1234, **6543'), ['4821', '7788', '1234', '6543']);
    const l = AccountLink(id: 'l', digits: '1234', accountId: 'card');
    expect((l.matches(card), l.matches('Paid 1,234.00'), l.matches('Ref 812345')), (true, false, false));
  });

  test('debited, credited and own-account words choose the way', () {
    expect(moneyWord(card)?.$1, MoneyWay.out);
    expect(moneyWord('LKR 5,000 credited to AC **1234')?.$2, 'credited');
    expect(moneyWord('LKR 5,000 debited and sent to your own account')?.$1, MoneyWay.transfer);
    expect(moneyWord('Hello'), isNull);
  });

  test('a linked number picks the account, and a waiting item moves when the link is saved', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    s.importNotices([notice('n1', card)]);
    expect(s.detections.firstWhere((d) => d.id == 'n1').accountId, isNot('card'));
    expect(s.unlinkedNumbers(), contains('1234'));
    expect(s.saveLink(AccountLink(id: s.newLinkId(), digits: '1234', accountId: 'card')), 1);
    expect(s.detections.firstWhere((d) => d.id == 'n1').accountId, 'card');
    s.importNotices([notice('n2', card.replaceAll('1,750.00', '90.00'))]);
    expect(s.detections.firstWhere((d) => d.id == 'n2').accountId, 'card');
    expect(s.unlinkedNumbers(), isNot(contains('1234')));
  });

  test('a rule renames the shop and sets its category, but a template category wins', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    s.importNotices([notice('n1', 'USD 820.00 debited from AC **1234 via POS at UBER TRIP HELP.UBER.COM 61200958')]);
    expect(s.saveRule(CaptureRule(id: s.newRuleId(), contains: 'uber', rename: 'Uber', categoryId: 'transport')), 1);
    final d = s.detections.firstWhere((d) => d.id == 'n1');
    expect((d.merchant, d.suggestedCategoryId), ('Uber', 'transport'));
    expect(d.reason, contains('rule'));

    s.saveTemplate(MessageTemplate(id: 'tp', name: 'Card', sample: card, slots: guessSlots(card), isIncome: false, categoryId: 'food'));
    s.importNotices([notice('n2', card.replaceAll('Corner Cafe', 'UBER EATS'))]);
    final e = s.detections.firstWhere((d) => d.id == 'n2');
    expect((e.merchant, e.suggestedCategoryId), ('Uber', 'food'));
    expect(KaasiStore()..applySharedSettings(s.sharedSettings), isA<KaasiStore>().having((x) => x.rules.single.rename, 'rule', 'Uber'));
  });

  test('a transfer template sends Review a move between the two accounts', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    const sample = 'LKR 10,000.00 transferred from AC **1111 to your own account **2222';
    s.saveTemplate(
      MessageTemplate(id: 'tp', name: 'Savings', sample: sample, slots: guessSlots(sample), isIncome: false, isTransfer: true, accountId: 'main', toAccountId: 'savings'),
    );
    s.importNotices([notice('n1', sample.replaceAll('10,000.00', '2,500.00'))]);
    final d = s.detections.firstWhere((d) => d.id == 'n1');
    expect((d.accountId, d.toAccountId, d.amount, d.suggestedCategoryId), ('main', 'savings', 2500.0, null));
    final back = MessageTemplate.fromJson(s.templates.single.toJson())!;
    expect((back.isTransfer, back.toAccountId), (true, 'savings'));
  });

  testWidgets('the template editor picks Money in from "credited" and can be a transfer', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 7200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore();
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => openTemplateEditor(context, sample: 'LKR 5,000.00 credited to AC **1234 from John Silva'),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.textContaining('says "credited"'), findsOneWidget);
    expect(find.text('RECEIVED INTO'), findsOneWidget);
    expect(find.text('Link ••1234'), findsOneWidget);
    await t.tap(find.text('Transfer'));
    await t.pump();
    expect((find.text('MOVED TO').evaluate().length, find.text('CATEGORY').evaluate().length), (1, 0));
  });
}
