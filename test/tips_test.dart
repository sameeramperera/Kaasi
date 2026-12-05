import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kasi/data/kasi_store.dart';

void main() {
  test('the sums tip shows once, then stays hidden after a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final s = KasiStore();
    await s.loadSettings();
    expect(s.seenSumTip, isFalse);
    s.markSumTipSeen();
    await Future<void>.delayed(Duration.zero);
    final again = KasiStore();
    await again.loadSettings();
    expect(again.seenSumTip, isTrue);
  });
}
