import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import 'package:kaasi/widgets/common.dart';

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day, 9, 30);
  final yesterday = DateTime(now.year, now.month, now.day - 1, 21);
  final earlier = DateTime(now.year, now.month, now.day - 5);
  final lastYear = DateTime(now.year - 1, 3, 14);

  test('amounts drop decimals only when whole', () {
    expect(plainAmount(1250), '1250');
    expect(plainAmount(18.5), '18.50');
    expect(plainAmount(2.25, decimals: 1), '2.3');
    expect(plainAmount(3, decimals: 1), '3');
  });

  test('days read Today, Yesterday, then the date in the asked pattern', () {
    expect(isToday(today), isTrue);
    expect(isToday(yesterday), isFalse);
    expect(dayLabel(today), 'Today');
    expect(dayLabel(yesterday), 'Yesterday');
    expect(dayLabel(earlier, pattern: 'EEE d'), DateFormat('EEE d').format(earlier));
    expect(dayLabel(lastYear), '14 Mar');
    expect(dayLabel(lastYear, otherYear: 'd MMM yyyy'), '14 Mar ${now.year - 1}');
  });

  test('dated labels add the short date after Today and Yesterday', () {
    expect(dayLabel(today, dated: true), 'Today, ${DateFormat('d MMM').format(today)}');
    expect(dayLabel(yesterday, dated: true), 'Yesterday, ${DateFormat('d MMM').format(yesterday)}');
    expect(dayLabel(earlier, pattern: 'EEE, d MMM', dated: true), DateFormat('EEE, d MMM').format(earlier));
  });
}
