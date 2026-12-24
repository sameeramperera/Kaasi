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

enum IgnoreBy { words, message, sender }

const _months =
    'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?|'
    'mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?';

/// A message with what changes between sends blanked out: every word with a digit in it (amounts, dates, times,
/// card ends, reference numbers) and month and day names. Two messages from the same template have the same shape.
String messageShape(String message) => message
    .toLowerCase()
    .replaceAll(RegExp(r'\S*\d\S*'), '#')
    .replaceAll(RegExp('\\b(?:$_months)\\b'), '#')
    .replaceAll(RegExp(r'[^\p{L}#]+', unicode: true), ' ')
    .replaceAll(RegExp(r'(?:# ?)+'), '# ')
    .trim();

/// Renames a shop and picks its category when a captured message mentions it.
@immutable
class CaptureRule {
  const CaptureRule({
    required this.id,
    required this.contains,
    this.rename,
    this.categoryId,
    this.categoryIds = const [],
    this.ignore = false,
    this.by = IgnoreBy.words,
  });

  final String id;

  /// Looked for, ignoring case, in Paid to and the whole message.
  final String contains;
  final String? rename;
  final String? categoryId;

  /// Messages this rule matches are not read as transactions at all, so they never reach Review.
  final bool ignore;

  /// For an ignore rule: what [contains] is. Some words, a whole message (its dates and numbers may differ), or who sent it.
  final IgnoreBy by;

  /// Every category the rule offers, in Review the person picks one or splits between them. [categoryId] is the first.
  final List<String> categoryIds;

  /// All of them, or just [categoryId] for a rule with one.
  List<String> get all => categoryIds.length > 1 ? categoryIds : [?categoryId];

  bool matches(String merchant, String text) {
    final w = contains.trim().toLowerCase();
    return w.isNotEmpty && (merchant.toLowerCase().contains(w) || text.toLowerCase().contains(w));
  }

  /// Whether an ignore rule drops this message. [app] is the app that showed it, [title] its heading (often the sender).
  bool ignores({required String app, required String title, required String text}) {
    if (!ignore || contains.trim().isEmpty) return false;
    switch (by) {
      case IgnoreBy.words:
        return matches('', '$title\n$text');
      case IgnoreBy.message:
        final want = messageShape(contains);
        return want.isNotEmpty && (messageShape(text) == want || messageShape('$title\n$text') == want);
      case IgnoreBy.sender:
        final who = contains.trim().toLowerCase();
        return app.trim().toLowerCase() == who || title.trim().toLowerCase() == who;
    }
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'contains': contains,
    'rename': ?rename,
    'category': ?categoryId,
    if (categoryIds.length > 1) 'categories': categoryIds,
    if (ignore) 'ignore': true,
    if (ignore && by != IgnoreBy.words) 'by': by.name,
  };

  static CaptureRule? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['contains'] is! String) return null;
    final ids = j['categories'] is List
        ? [
            for (final x in j['categories'] as List)
              if (x is String) x,
          ]
        : <String>[];
    return CaptureRule(
      id: j['id'] as String,
      contains: j['contains'] as String,
      rename: j['rename'] as String?,
      categoryId: j['category'] as String?,
      categoryIds: ids.length > 1 ? ids : const [],
      ignore: j['ignore'] == true,
      by: IgnoreBy.values.firstWhere((b) => b.name == j['by'], orElse: () => IgnoreBy.words),
    );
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
