import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kaasi/widgets/common.dart';

void main() {
  test('groupDigits puts commas in whole parts only, in sums too', () {
    expect(groupDigits('1250000'), '1,250,000');
    expect(groupDigits('1250000.5'), '1,250,000.5');
    expect(groupDigits('0.12345'), '0.12345');
    expect(groupDigits('1000+2500×3'), '1,000+2,500×3');
    expect(groupDigits('-275.00'), '-275.00');
    expect(groupDigits('1,2,3,4'), '1,234');
    expect(groupDigits('1000+'), '1,000+');
    expect(groupDigits(''), '');
  });

  test('the formatter keeps the cursor after the same digit', () {
    final f = AmountInputFormatter();
    TextEditingValue v(String t, int at) => TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: at),
    );
    var out = f.formatEditUpdate(v('100', 3), v('1000', 4));
    expect((out.text, out.selection.baseOffset), ('1,000', 5));
    out = f.formatEditUpdate(v('1,000', 2), v('1,5000', 3));
    expect((out.text, out.selection.baseOffset), ('15,000', 2));
    out = f.formatEditUpdate(v('1,000', 5), v('1,00', 4));
    expect((out.text, out.selection.baseOffset), ('100', 3));
    expect(parseAmount('1,250,000.5'), 1250000.5);
  });
}
