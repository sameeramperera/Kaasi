import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/data/models.dart';
import 'package:kaasi/widgets/common.dart';
import 'package:kaasi/widgets/currency_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

String press(String keys, int decimals) {
  var t = '';
  for (final k in keys.split(' ')) {
    t = applyAmountKey(t, k, decimals: decimals);
  }
  return t;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('every currency has a unique code, a name, a symbol and its flag', () {
    expect(currencies.length, 162);
    expect(currencies.map((c) => c.code).toSet().length, currencies.length);
    for (final c in currencies) {
      expect(c.name, isNotEmpty);
      expect(c.symbol, isNotEmpty);
      if (c.flag != null) expect(File(c.flag!).existsSync(), isTrue, reason: c.flag);
    }
    for (final code in countryCurrency.values) {
      expect(currencies.any((c) => c.code == code), isTrue, reason: code);
    }
  });

  test('search finds a currency by code, name, symbol or country', () {
    expect(findCurrencies('jpy').map((c) => c.code), contains('JPY'));
    expect(findCurrencies('yen').map((c) => c.code), contains('JPY'));
    expect(findCurrencies('₹').map((c) => c.code), ['INR']);
    expect(findCurrencies('germany').map((c) => c.code), ['EUR']);
    expect(findCurrencies('zzzz'), isEmpty);
  });

  test('amounts show with the currency\'s own decimals', () {
    final s = KaasiStore();
    s.setCurrency('JPY');
    expect(s.money(1250.4), '¥ 1,250');
    s.setCurrency('KWD');
    expect(s.money(12.5), 'KWD 12.500');
    s.setCurrency('USD');
    expect(s.money(12.5), r'$ 12.50');
  });

  test('typing follows the currency\'s decimals', () {
    expect(press('1 2 . 5', 0), '125');
    expect(press('1 . 2 5 0 5', 3), '1.250');
    expect(press('1 . 2 5 5 + 1 =', 3), '2.255');
    expect(press('1 0 0 + 2 5 =', 0), '125');
  });
}
