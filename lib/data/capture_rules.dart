import 'package:flutter/foundation.dart' show immutable;

/// The end of a card or account number in bank messages, tied to a Kaasi account.
@immutable
class AccountLink {
  const AccountLink({required this.id, required this.digits, required this.accountId});

  final String id;

  /// 3 to 6 digits, e.g. 6789 for **6789.
  final String digits;
  final String accountId;

  /// Not part of a longer number or an amount like 5,394.00.
  bool matches(String text) => RegExp('(?<![0-9.,])$digits(?![.,]?[0-9])').hasMatch(text);

  Map<String, Object?> toJson() => {'id': id, 'digits': digits, 'account': accountId};

  static AccountLink? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['digits'] is! String || j['account'] is! String) return null;
    return AccountLink(id: j['id'] as String, digits: j['digits'] as String, accountId: j['account'] as String);
  }
}

/// Masked card and account numbers in a message: **6789, xx4821, ending 1234, A/C ...7788.
List<String> maskedNumbers(String text) {
  final re = RegExp(r'(?:[*xX#•.]{2,}\s?|ending(?:\s+in)?\s+|\b(?:a/?c|acct?|card)(?:\s*no\.?)?\s*[:#]?\s*[*xX#•.]*)(\d{3,6})(?!\d)', caseSensitive: false);
  return {for (final m in re.allMatches(text)) m.group(1)!}.toList();
}

/// Renames a shop and picks its category when a captured message mentions it.
@immutable
class CaptureRule {
  const CaptureRule({required this.id, required this.contains, this.rename, this.categoryId});

  final String id;

  /// Looked for, ignoring case, in Paid to and the whole message.
  final String contains;
  final String? rename;
  final String? categoryId;

  bool matches(String merchant, String text) {
    final w = contains.trim().toLowerCase();
    return w.isNotEmpty && (merchant.toLowerCase().contains(w) || text.toLowerCase().contains(w));
  }

  Map<String, Object?> toJson() => {'id': id, 'contains': contains, 'rename': ?rename, 'category': ?categoryId};

  static CaptureRule? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['contains'] is! String) return null;
    return CaptureRule(id: j['id'] as String, contains: j['contains'] as String, rename: j['rename'] as String?, categoryId: j['category'] as String?);
  }
}

enum MoneyWay { out, inn, transfer }

/// The first word in [text] that says which way the money went, e.g. debited or credited.
(MoneyWay, String)? moneyWord(String text) {
  const words = {
    MoneyWay.transfer: r'own account|self[- ]?transfer|between (?:your |own )?accounts',
    MoneyWay.out: r'debited|debit|spent|purchase[d]?|paid|withdrawn|withdrawal|charged|sent|deducted',
    MoneyWay.inn: r'credited|received|deposited|refund(?:ed)?|cashback',
  };
  (MoneyWay, String, int)? best;
  for (final e in words.entries) {
    final m = RegExp('\\b(?:${e.value})\\b', caseSensitive: false).firstMatch(text);
    if (m == null) continue;
    // Says "own account" anywhere: a transfer, whatever else it says.
    final at = e.key == MoneyWay.transfer ? -1 : m.start;
    if (best == null || at < best.$3) best = (e.key, m.group(0)!, at);
  }
  return best == null ? null : (best.$1, best.$2);
}
