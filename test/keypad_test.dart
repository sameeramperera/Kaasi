import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaasi/widgets/amount_keypad.dart';
import 'package:kaasi/widgets/common.dart';

String press(String keys, [String start = '']) {
  var t = start;
  for (final k in keys.split(' ')) {
    t = applyAmountKey(t, k);
  }
  return t;
}

void main() {
  test('typing numbers and decimals', () {
    expect(press('1 2 5 0'), '1250');
    expect(press('. 5'), '0.5');
    expect(press('3 . 7 5 9'), '3.75');
    expect(press('3 . .'), '3.');
    expect(press('0 7'), '7');
  });

  test('operators', () {
    expect(press('+'), '');
    expect(press('1 0 + ×'), '10×');
    expect(press('5 . +'), '5+');
    expect(press('1 0 0 0 + 2 5 0'), '1000+250');
  });

  test('delete and equals', () {
    expect(press('1 2 ⌫'), '1');
    expect(press('⌫'), '');
    expect(press('1 0 0 0 + 2 5 0 ='), '1250');
    expect(press('3 × 2 . 7 5 ='), '8.25');
    expect(press('1 . 5 + 1 ='), '2.5');
    expect(press('4 2 ='), '42');
    expect(press('9 + ='), '9');
  });

  test('a computer keyboard maps onto the pad', () {
    String? k(LogicalKeyboardKey key, [String? ch]) =>
        AmountKeypad.keyFor(KeyDownEvent(physicalKey: PhysicalKeyboardKey.keyA, logicalKey: key, character: ch, timeStamp: Duration.zero));
    expect(k(LogicalKeyboardKey.digit7, '7'), '7');
    expect(k(LogicalKeyboardKey.period, '.'), '.');
    expect(k(LogicalKeyboardKey.add, '+'), '+');
    expect(k(LogicalKeyboardKey.asterisk, '*'), '×');
    expect(k(LogicalKeyboardKey.keyX, 'x'), '×');
    expect(k(LogicalKeyboardKey.equal, '='), '=');
    expect(k(LogicalKeyboardKey.backspace), '⌫');
    expect(k(LogicalKeyboardKey.enter), '✓');
    expect(k(LogicalKeyboardKey.keyA, 'a'), isNull);
  });
}
