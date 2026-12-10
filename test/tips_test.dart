import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';

void main() {
  test('the sums tip shows once, then stays hidden after a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final s = KaasiStore();
    await s.loadSettings();
    expect(s.seenSumTip, isFalse);
    s.markSumTipSeen();
    await Future<void>.delayed(Duration.zero);
    final again = KaasiStore();
    await again.loadSettings();
    expect(again.seenSumTip, isTrue);
  });
}
