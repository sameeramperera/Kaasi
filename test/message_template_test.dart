import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';

import 'package:kaasi/data/message_template.dart';
import 'package:kaasi/screens/templates_screen.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

const sample = '''USD 1,750.00 debited from AC **1234 via POS at Corner Cafe 61200958
07/12/2026 17:54:47
To Inq Call 0100000000
Get protected -Do not Share OTP''';

String marked(String text, List<Slot> slots) => [for (final s in slots) '${s.kind.name}:${text.substring(s.start, s.end)}'].join(' | ');

void main() {
  test('the amount, shop, date, time and long numbers are found in a pasted message', () {
    expect(marked(sample, guessSlots(sample)), 'amount:USD 1,750.00 | party:Corner Cafe | skip:61200958 | skip:07/12/2026 | skip:17:54:47 | skip:0100000000');
  });

  test('a message like the sample gives its amount and shop; other messages do not match', () {
    final t = MessageTemplate(id: 't', name: 'Card', sample: sample, slots: guessSlots(sample), isIncome: false);
    final m = t.match('''USD 12,400.50 debited from AC **1234 via POS at Green Grocer Central 70012345
08/12/2026 09:02:11
To Inq Call 0100000000
Get protected -Do not Share OTP''')!;
    expect((m.amount, m.party), (12400.5, 'Green Grocer Central'));
    // Another card.
    expect(t.match(sample.replaceAll('1234', '9999')), isNull);
    expect(t.match('Your OTP is 123456'), isNull);
    // Spacing and line breaks may differ.
    expect(t.match(sample.replaceAll('\n', ' '))?.amount, 1750);
  });

  test('without a Paid to part the template still matches, and saved templates load back', () {
    final slots = guessSlots(sample).where((s) => s.kind != SlotKind.party).toList()
      ..add(Slot(sample.indexOf('Corner Cafe'), sample.indexOf('Corner Cafe') + 'Corner Cafe'.length, SlotKind.skip));
    final t = MessageTemplate(id: 't', name: 'Card', sample: sample, slots: slots, isIncome: false, party: 'Food court', categoryId: 'food');
    expect(t.match(sample)?.party, isNull);
    final back = MessageTemplate.fromJson(t.toJson())!;
    expect((back.party, back.categoryId, back.match(sample)?.amount), ('Food court', 'food', 1750));
  });

  test('a matching notification arrives in Review filled in, and a new template fills in ones already waiting', () {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore()..detections.clear();
    final note = {'id': 'n1', 'app': 'Bank', 'title': 'Bank', 'text': sample, 'time': DateTime(2026, 12, 7, 17, 55).millisecondsSinceEpoch};
    s.importNotices([note]);
    expect(s.detections.single.reason, isNot(contains('template')));

    final t = MessageTemplate(id: s.newTemplateId(), name: 'Card', sample: sample, slots: guessSlots(sample), isIncome: false, accountId: 'cash', categoryId: 'food');
    expect(s.saveTemplate(t), 1);
    final d = s.detections.single;
    expect((d.merchant, d.amount, d.accountId, d.suggestedCategoryId, d.reason), ('Corner Cafe', 1750, 'cash', 'food', 'From your template "Card"'));

    s.importNotices([
      {...note, 'id': 'n2', 'text': sample.replaceAll('1,750.00', '980.00').replaceAll('Corner Cafe', 'Pizza Place')},
    ]);
    expect(s.detections.firstWhere((x) => x.id == 'n2').merchant, 'Pizza Place');
    expect(KaasiStore()..applySharedSettings(s.sharedSettings), isA<KaasiStore>().having((x) => x.templates.single.name, 'template', 'Card'));
  });

  testWidgets('the editor marks a pasted message, shows what it reads, and saves', (t) async {
    SharedPreferences.setMockInitialValues({});
    // A tall phone, so every chip is on screen.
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
                  onPressed: () => openTemplateEditor(context, sample: sample),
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
    expect(find.textContaining('Paid to Corner Cafe', findRichText: true), findsOneWidget);
    expect(find.text('Kaasi reads'), findsOneWidget);
    await t.tap(find.text('Food'));
    await t.pump();
    await t.tap(find.text('Save template'));
    await t.pumpAndSettle();
    expect((s.templates.single.name, s.templates.single.categoryId), ('Payments like Corner Cafe', 'food'));
  });

  testWidgets('the tester shows which template catches a message and fires it to Review', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(1080, 7200);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final s = KaasiStore();
    s.saveTemplate(MessageTemplate(id: 'tp', name: 'Card', sample: sample, slots: guessSlots(sample), isIncome: false, categoryId: 'food'));
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(onPressed: () => openTemplateTester(context), child: const Text('open')),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, sample.replaceAll('1,750.00', '980.50').replaceAll('Corner Cafe', 'City Market'));
    await t.pump();
    expect(find.text('Caught by "Card"'), findsOneWidget);
    expect(find.text('City Market'), findsOneWidget);
    final before = s.detections.length;
    await t.tap(find.text('Fire notification'));
    await t.pump();
    final d = s.detections.firstWhere((x) => x.id.startsWith('test'));
    expect((s.detections.length - before, d.merchant, d.amount, d.suggestedCategoryId), (1, 'City Market', 980.5, 'food'));
    await t.enterText(find.byType(TextField).first, 'Your OTP is 123456');
    await t.pump();
    expect((find.text('Nothing catches this').evaluate().length, find.text('Make a template from it').evaluate().length), (1, 1));
    await t.pumpAndSettle(const Duration(seconds: 5));
  });
}
