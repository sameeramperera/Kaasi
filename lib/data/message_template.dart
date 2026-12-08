import 'package:flutter/foundation.dart' show immutable;

import 'notice_parser.dart';

/// What a marked part of a sample message stands for.
enum SlotKind {
  amount('Amount'),
  party('Paid to'),
  skip('Changes');

  const SlotKind(this.label);
  final String label;
}

/// A marked range of the sample: [start] inclusive, [end] exclusive.
@immutable
class Slot {
  const Slot(this.start, this.end, this.kind);
  final int start;
  final int end;
  final SlotKind kind;

  Map<String, Object?> toJson() => {'s': start, 'e': end, 'k': kind.name};

  static Slot? fromJson(Object? j) {
    if (j is! Map || j['s'] is! int || j['e'] is! int) return null;
    return Slot(j['s'] as int, j['e'] as int, SlotKind.values.firstWhere((k) => k.name == j['k'], orElse: () => SlotKind.skip));
  }
}

/// What a template read from a message.
class TemplateMatch {
  const TemplateMatch(this.amount, this.party);
  final double amount;
  final String? party;
}

/// A bank message with its changing parts marked, and what to fill in when one like it arrives.
@immutable
class MessageTemplate {
  MessageTemplate({
    required this.id,
    required this.name,
    required this.sample,
    required List<Slot> slots,
    required this.isIncome,
    this.accountId,
    this.categoryId,
    this.party,
    this.isTransfer = false,
    this.toAccountId,
  }) : slots = List.unmodifiable([...slots]..sort((a, b) => a.start.compareTo(b.start)));

  final String id;
  final String name;
  final String sample;
  final List<Slot> slots;
  final bool isIncome;

  /// Money between own accounts: from [accountId] to [toAccountId].
  final bool isTransfer;

  /// Null: the account linked to the card or account number in the message.
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;

  /// Paid to (or received from) when no part of the message is marked as Paid to.
  final String? party;

  bool get hasAmount => slots.any((s) => s.kind == SlotKind.amount);

  late final RegExp? _pattern = _compile();

  RegExp? _compile() {
    if (!hasAmount) return null;
    final b = StringBuffer(r'^\s*');
    var at = 0;
    // Any run of spaces or line breaks matches any other.
    void literal(String s) => b.write(s.splitMapJoin(RegExp(r'\s+'), onMatch: (_) => r'\s+', onNonMatch: RegExp.escape));

    for (final s in slots) {
      if (s.start < at || s.end > sample.length || s.start >= s.end) return null;
      literal(sample.substring(at, s.start));
      b.write(switch (s.kind) {
        SlotKind.amount => r'(?<amount>[\s\S]+?)',
        SlotKind.party => r'(?<party>[\s\S]+?)',
        SlotKind.skip => _skipLike(sample.substring(s.start, s.end)),
      });
      at = s.end;
    }
    literal(sample.substring(at));
    b.write(r'\s*$');
    // A second Amount or Paid to repeats a group name, which RegExp refuses.
    try {
      return RegExp(b.toString(), caseSensitive: false);
    } on FormatException {
      return null;
    }
  }

  /// Shaped like the sample's text, so it can't swallow its neighbours.
  static String _skipLike(String t) {
    if (RegExp(r'^\d+$').hasMatch(t)) return r'\d+';
    if (RegExp(r'^[\d/.:\-]+$').hasMatch(t)) return r'[\d/.:\-]+';
    if (!RegExp(r'\s').hasMatch(t)) return r'\S+';
    return r'[\s\S]*?';
  }

  /// Null when [text] is not a message like the sample.
  TemplateMatch? match(String text) {
    final m = _pattern?.firstMatch(text.trim());
    if (m == null) return null;
    final amount = _amountIn(m.namedGroup('amount')!);
    if (amount == null || amount <= 0) return null;
    final party = slots.any((s) => s.kind == SlotKind.party) ? m.namedGroup('party')!.trim() : null;
    return TemplateMatch(amount, party == null || party.isEmpty ? null : party);
  }

  static double? _amountIn(String raw) {
    final digits = RegExp(r"\d[\d.,  '’]*").firstMatch(raw)?.group(0);
    return digits == null ? null : parseNumber(digits.trim());
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'sample': sample,
    'slots': [for (final s in slots) s.toJson()],
    'income': isIncome,
    if (isTransfer) 'transfer': true,
    if (accountId != null) 'account': accountId,
    if (toAccountId != null) 'to': toAccountId,
    if (categoryId != null) 'category': categoryId,
    if (party != null) 'party': party,
  };

  static MessageTemplate? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['sample'] is! String) return null;
    return MessageTemplate(
      id: j['id'] as String,
      name: j['name'] as String? ?? 'Template',
      sample: j['sample'] as String,
      slots: (j['slots'] as List? ?? const []).map(Slot.fromJson).whereType<Slot>().toList(),
      isIncome: j['income'] == true,
      isTransfer: j['transfer'] == true,
      accountId: j['account'] as String?,
      toAccountId: j['to'] as String?,
      categoryId: j['category'] as String?,
      party: j['party'] as String?,
    );
  }
}

/// Marks the amount, who was paid, dates, times and long numbers in a pasted message.
List<Slot> guessSlots(String sample) {
  final slots = <Slot>[];
  bool free(int s, int e) => slots.every((x) => e <= x.start || s >= x.end);
  void add(int s, int e, SlotKind k) {
    if (s < e && free(s, e)) slots.add(Slot(s, e, k));
  }

  final amount = amountRanges(sample).firstOrNull;
  if (amount != null) add(amount.$1, amount.$2, SlotKind.amount);

  final notice = readNotice('', sample);
  final party = notice?.party;
  if (party != null) {
    final i = sample.toLowerCase().indexOf(party.toLowerCase());
    if (i >= 0) add(i, i + party.length, SlotKind.party);
  }

  for (final re in [
    RegExp(r'\b\d{1,4}[/.-]\d{1,2}[/.-]\d{1,4}\b'),
    RegExp(r'\b\d{1,2}:\d{2}(?::\d{2})?(?:\s?[AaPp][Mm])?\b'),
    RegExp(r'\b\d{1,2}[- ](?:jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*[- ]\d{2,4}\b', caseSensitive: false),
    // Terminal, reference and balance numbers.
    RegExp(r'\b\d{6,}\b'),
  ]) {
    for (final m in re.allMatches(sample)) {
      add(m.start, m.end, SlotKind.skip);
    }
  }
  // Other money in the message, such as a balance.
  for (final r in amountRanges(sample).skip(1)) {
    add(r.$1, r.$2, SlotKind.skip);
  }
  return slots..sort((a, b) => a.start.compareTo(b.start));
}
