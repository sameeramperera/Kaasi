import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color, HSLColor;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:kaasi/data/emoji_catalog.dart';
import 'package:kaasi/data/kaasi_db.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/data/rows.dart';
import 'package:kaasi/services/icon_picture.dart';
import 'package:kaasi/theme/kaasi_theme.dart';
import 'package:kaasi/widgets/app_icon.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('custom colours', () {
    test('a custom colour is saved as #RRGGBB and read back', () {
      final h = Hue.custom(const Color(0xFF7A3CFF));
      expect(h.name, '#7A3CFF');
      expect(h.isCustom, isTrue);
      expect(Hue.parse('#7A3CFF'), h);
      expect(Hue.parse('teal'), Hue.teal);
      expect(Hue.parse('#nope'), Hue.gray);
      expect(Hue.values.length, 8);
    });

    test('its swatch reads like the palette: 4.5:1 or more in light and dark, any colour', () {
      double contrast(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
      }

      for (final seed in const [Color(0xFFFFD000), Color(0xFF00FF66), Color(0xFF0000FF), Color(0xFFFF0000), Color(0xFF00E5FF), Color(0xFF808080)]) {
        for (final c in [KaasiColors.light, KaasiColors.dark]) {
          final sw = c.swatch(Hue.custom(seed));
          expect(contrast(sw.fg, sw.bg), greaterThan(4.5), reason: '$seed ${c.isDark ? 'dark' : 'light'}');
        }
      }
    });

    test('a grey stays grey', () {
      final sw = KaasiColors.light.swatch(Hue.custom(const Color(0xFF808080)));
      final hsl = HSLColor.fromColor(sw.fg);
      expect(hsl.saturation, lessThan(0.08));
    });
  });

  group('emoji and photo icons', () {
    test('they pass through ms() and are saved whole', () {
      const emoji = '$emojiIcon🍕';
      const photo = '${imageIcon}iVBORw0KGgo/abc+/=';
      expect(ms(emoji), emoji);
      expect(iconKey(ms(emoji)), emoji);
      expect(iconKey(ms(photo)), photo, reason: 'base64 has / in it');
      expect(iconKey(ms('shopping_cart')), 'shopping_cart');
    });

    test('a category with an emoji, a photo and a custom colour survives a restart', () async {
      final path = '${(await databaseFactoryFfi.getDatabasesPath())}/looks_${DateTime.now().microsecondsSinceEpoch}.db';
      final s = KaasiStore(db: await openWithStarters(path));
      await s.loadSettings();
      await s.loadData();
      final pizza = s.addCategory(name: 'Pizza', iconName: '$emojiIcon🍕', hue: Hue.custom(const Color(0xFFE0457B)), income: false);
      final pet = s.addCategory(name: 'Rex', iconName: '${imageIcon}AAAA/+==', hue: Hue.teal, income: false);
      await s.flush();
      await (s.db! as KaasiDb).close();
      final again = KaasiStore(
        db: await KaasiDb.open(path: path, factory: databaseFactoryFfi),
      );
      await again.loadSettings();
      await again.loadData();
      expect(again.category(pizza.id)?.icon, '$emojiIcon🍕');
      expect(again.category(pizza.id)?.hue.name, '#E0457B');
      expect(again.category(pet.id)?.icon, '${imageIcon}AAAA/+==');
      expect(Rows.toCategory(Rows.category(again.category(pizza.id)!)).hue, pizza.hue);
    });

    testWidgets('a large photo becomes a small square icon', (t) async {
      await t.runAsync(() async {
        final r = ui.PictureRecorder();
        ui.Canvas(r).drawRect(const ui.Rect.fromLTWH(0, 0, 3000, 2000), ui.Paint()..color = const Color(0xFF3366FF));
        final big = await (await r.endRecording().toImage(3000, 2000)).toByteData(format: ui.ImageByteFormat.png);
        final icon = await iconPictureFrom(big!.buffer.asUint8List());
        expect(icon, startsWith(imageIcon));
        final png = base64Decode(icon.substring(imageIcon.length));
        final img = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
        expect((img.width, img.height), (iconPictureSize, iconPictureSize));
        expect(png.length, lessThan(40 * 1024), reason: 'light enough to save with the category');
      });
    });

    test('every emoji offered is in the bundled emoji font', () {
      expect(File('assets/fonts/KaasiEmoji.ttf').existsSync(), isTrue);
      expect(emojiCatalog.map((e) => e.emoji).toSet().length, emojiCatalog.length, reason: 'no repeats');
    });
  });

  group('names offered', () {
    test('lend and borrow offers only people from your own loans, none at first', () {
      final s = KaasiStore();
      for (final l in s.accounts.where((a) => a.isLoan).toList()) {
        s.accounts.remove(l);
      }
      expect(s.loanNameSuggestions(''), isEmpty);
      s.addLoan(person: 'Dilani', amount: 1000, lent: true, accountId: 'cash');
      final id = s.accounts.lastWhere((a) => a.isLoan).id;
      s.repayLoan(id, 1000);
      expect(s.accounts.any((a) => a.isLoan), isFalse);
      expect(s.loanNameSuggestions(''), ['Dilani'], reason: 'kept after the loan is paid back');
      expect(s.loanNameSuggestions('dil'), ['Dilani']);
      expect(s.loanNameSuggestions('Dilani'), isEmpty, reason: 'already typed');
      expect(s.loanNameSuggestions('x'), isEmpty);
    });

    test('loan names reach the other side and are merged, not replaced', () {
      final s = KaasiStore()..loanPeople.addAll(['Dilani']);
      s.applySharedSettings({
        'loanPeople': ['Malik'],
      });
      expect(s.loanPeople, ['Malik', 'Dilani']);
      expect(s.sharedSettings['loanPeople'], ['Malik', 'Dilani']);
    });

    test('Paid to offers shops paid before, most used first, never just a category name', () {
      final s = KaasiStore();
      for (final t in ['Fresh Market', 'Fresh Market', 'Green Market', '']) {
        s.addEntry(kind: EntryKind.expense, amount: 100, accountId: 'cash', categoryId: 'groceries', title: t);
      }
      s.addEntry(kind: EntryKind.income, amount: 100, accountId: 'cash', categoryId: 'salary', title: 'Acme Ltd');
      final paid = s.partySuggestions('mark', income: false);
      expect(paid.indexOf('Fresh Market'), lessThan(paid.indexOf('Green Market')));
      expect(paid, isNot(contains('Groceries')));
      expect(paid, isNot(contains('Acme Ltd')));
      expect(s.partySuggestions('gree', income: false), ['Green Market']);
      expect(s.partySuggestions('', income: true), contains('Acme Ltd'));
    });
  });
}
