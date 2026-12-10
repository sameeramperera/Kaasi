import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../data/split.dart';
import '../platform/platform.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/amount_keypad.dart';
import '../widgets/app_icon.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';
import 'new_category_sheet.dart' show showNewCategorySheet;
import 'settings_screen.dart' show KaasiSwitch;

/// A page on the phone, a dialog on a wide screen. [entry] or [detection] is a payment to split instead of a new bill.
Future<void> openQuickSplit(BuildContext context, {Entry? entry, Detection? detection}) {
  if (isDesktop(context)) return showKaasiSheet<void>(context, (_) => QuickSplit(entry: entry, detection: detection));
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => QuickSplit(entry: entry, detection: detection, page: true),
    ),
  );
}

/// What the keypad typed, such as "450×2+300", worked out; null while it's empty or half typed.
double? calcValue(String t) => parseAmount(t.replaceAll(RegExp(r'[+×.]$'), ''));

class _Person {
  _Person([String name = '']) : name = TextEditingController(text: name);
  final TextEditingController name;

  /// As typed on the keypad.
  String amount = '';

  int get cents => toCents(calcValue(amount) ?? 0);

  void dispose() => name.dispose();
}

/// Three steps: the bill, who's in, then a check that says what will happen.
class QuickSplit extends StatefulWidget {
  const QuickSplit({super.key, this.entry, this.detection, this.page = false});
  final Entry? entry;
  final Detection? detection;

  /// A whole phone page, with the keypad pinned to the bottom.
  final bool page;

  @override
  State<QuickSplit> createState() => _QuickSplitState();
}

class _QuickSplitState extends State<QuickSplit> {
  late final store = context.read<KaasiStore>();
  Entry? get _entry => widget.entry;
  Detection? get _det => widget.detection;

  /// Splitting a payment Kaasi already has: its total, account and category are known, so step 1 is skipped.
  bool get _fixed => _entry != null || _det != null;

  late int _step = _fixed ? 1 : 0;
  late String _total = _fixed ? plainAmount(_entry?.amount ?? _det!.amount) : '';

  /// What the keypad is typing into: 'total', a [_Person], or null when it's closed.
  Object? _typing;
  late final _title = TextEditingController(text: _entry?.title ?? _det?.merchant ?? '');
  late String? _category = _entry?.categoryId ?? _det?.suggestedCategoryId;
  late String _account = _entry?.accountId ?? _det?.accountId ?? store.defaultAccountId();
  bool _iPaid = true;
  final _payer = TextEditingController();
  final _you = _Person('You');
  final _payerRow = _Person();

  /// Everyone else, apart from whoever paid when it wasn't you.
  final _people = <_Person>[];
  bool _amounts = false;

  @override
  void dispose() {
    for (final c in [_title, _payer]) {
      c.dispose();
    }
    for (final p in [_you, _payerRow, ..._people]) {
      p.dispose();
    }
    super.dispose();
  }

  String _m(int cents) => store.money(fromCents(cents));
  int get _bill => toCents(calcValue(_total) ?? 0);

  void _type(Object target) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _typing = target);
  }

  void _key(String k) => setState(() {
    final t = _typing;
    if (t == 'total') _total = applyAmountKey(_total, k);
    if (t is _Person) t.amount = applyAmountKey(t.amount, k);
  });

  void _clearTyped() => setState(() {
    final t = _typing;
    if (t == 'total') _total = '';
    if (t is _Person) t.amount = '';
  });

  void _closeKeypad() => setState(() => _typing = null);
  String get _payerName => _payer.text.trim();

  /// Everyone in the split, you first. Blank extra rows are left out.
  List<(String, _Person)> get _everyone => [
    ('You', _you),
    if (!_iPaid) (_payerName, _payerRow),
    for (final p in _people)
      if (p.name.text.trim().isNotEmpty || p.cents > 0) (p.name.text.trim(), p),
  ];

  /// Equal unless each person's amount is given; then tax and service are shared in proportion.
  SplitResult _split() => splitBill(_bill, [for (final e in _everyone) _amounts ? e.$2.cents : 0], _amounts ? SplitBy.spending : SplitBy.equally);

  String? _billProblem() {
    if (_bill <= 0) return 'Enter the bill total.';
    if (!_iPaid && _payerName.isEmpty) return 'Who paid?';
    if (!_iPaid && _payerName.toLowerCase() == 'you') return 'Pick "I paid" if it was you.';
    return null;
  }

  String? _peopleProblem(SplitResult r) {
    final all = _everyone;
    if (all.length < 2) return 'Add at least one more person.';
    final names = [for (final e in all.skip(1)) e.$1];
    if (names.any((n) => n.isEmpty)) return 'Give everyone a name.';
    final lower = [for (final n in names) n.toLowerCase()];
    if (lower.contains('you') || lower.toSet().length != lower.length) return 'Each person needs a different name.';
    if (r.hasNegative) return 'The discount is more than someone had.';
    if (!_iPaid && r.shares.first <= 0) return 'Your part is 0, so you owe nothing.';
    return null;
  }

  void _add([String name = '']) => setState(() {
    final blank = _people.where((p) => p.name.text.trim().isEmpty && p.cents == 0).firstOrNull;
    if (blank != null && name.isNotEmpty) {
      blank.name.text = name;
    } else {
      _people.add(_Person(name));
    }
  });

  void _remove(_Person p) => setState(() {
    _people.remove(p);
    p.dispose();
  });

  void _back() {
    if (_step == (_fixed ? 1 : 0)) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _step--;
        _typing = null;
      });
    }
  }

  final _receipt = GlobalKey();

  /// The line sent with the picture.
  String _shareText(SplitResult r) {
    final all = _everyone, what = _title.text.trim();
    final day = DateFormat('d MMM y').format(_entry?.date ?? _det?.at ?? DateTime.now());
    final others = [
      for (var i = 1; i < all.length; i++)
        if (_iPaid || i != 1) '${all[i].$1}: ${_m(r.shares[i])}',
    ];
    return [
      '${what.isEmpty ? 'Bill' : what} · $day',
      _iPaid ? 'I paid ${_m(_bill)}. Here\'s everyone\'s share:' : '$_payerName paid ${_m(_bill)}. My share is ${_m(r.shares.first)}.',
      if (_iPaid) others.join(' · '),
    ].join('\n');
  }

  /// The receipt as a picture, through the phone's share sheet.
  Future<void> _share(SplitResult r) async {
    final box = _receipt.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary) return;
    final image = await box.toImage(pixelRatio: 3);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    await shareImage(data.buffer.asUint8List(), _shareText(r), 'kaasi-split.png');
  }

  void _save(SplitResult r) {
    final all = _everyone;
    final others = {for (var i = 1; i < all.length; i++) all[i].$1: fromCents(r.shares[i])};
    final undo = store.saveSplit(
      myShare: fromCents(r.shares.first),
      others: _iPaid ? others : const {},
      accountId: _account,
      payer: _iPaid ? null : _payerName,
      title: _title.text.trim(),
      categoryId: _category,
      entry: _entry,
      detection: _det,
    );
    Navigator.of(context).pop();
    showToast(context, 'Split saved. See who owes what in Accounts.', onUndo: undo);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    context.watch<KaasiStore>();
    final steps = _fixed ? 2 : 3, at = _fixed ? _step : _step + 1;
    final title = switch (_step) {
      0 => 'New split',
      1 => 'Who\'s in?',
      _ => 'Check',
    };
    final keypad = _typing == null ? null : AmountKeypad(onKey: _key, onClear: _clearTyped, onDone: _closeKeypad);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            RoundIconButton(icon: ms(_step == (_fixed ? 1 : 0) ? 'close' : 'chevron_left'), label: 'Back', onTap: _back),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: ts(isDesktop(context) ? 19 : 26, 800, c.text, spacing: -0.4))),
            for (var i = 1; i <= steps; i++)
              Container(
                margin: const EdgeInsets.only(left: 4),
                width: 18,
                height: 6,
                decoration: BoxDecoration(color: i <= at ? c.accent : c.track, borderRadius: BorderRadius.circular(3)),
              ),
          ],
        ),
        const SizedBox(height: 18),
        switch (_step) {
          0 => _billStep(c),
          1 => _peopleStep(c),
          _ => _checkStep(c),
        },
      ],
    );
    if (!widget.page) return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [body, ?keypad]);
    return PopScope(
      canPop: _typing == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closeKeypad();
      },
      child: Scaffold(
        body: SafeArea(
          child: GestureDetector(
            onTap: _typing == null ? null : _closeKeypad,
            behavior: HitTestBehavior.translucent,
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [body]),
          ),
        ),
        bottomNavigationBar: keypad == null ? null : SafeArea(top: false, child: keypad),
      ),
    );
  }

  Widget _label(KaasiColors c, String t, {Widget? trailing}) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(t, style: ts(12, 700, c.muted))),
        ?trailing,
      ],
    ),
  );

  Widget _next(KaasiColors c, String? problem, VoidCallback onTap) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 18),
      if (problem != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(problem, style: ts(13, 600, c.muted)),
        ),
      PillButton(label: 'Next', onTap: problem == null ? onTap : null),
    ],
  );

  Widget _billStep(KaasiColors c) {
    final chosen = store.category(_category);
    final main = chosen == null ? null : (chosen.parentId == null ? chosen : store.category(chosen.parentId));
    final names = store.loanNameSuggestions('').take(4).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CalcBox(label: 'Bill total', text: _total, symbol: store.currency.symbol, active: _typing == 'total', big: true, onTap: () => _type('total')),
        const SizedBox(height: 10),
        _Field(
          child: TextField(
            controller: _title,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            onTap: _closeKeypad,
            style: ts(15, 600, c.text),
            decoration: InputDecoration(border: InputBorder.none, hintText: 'What for, e.g. Dinner', hintStyle: ts(15, 500, c.muted)),
          ),
        ),
        _label(c, 'WHO PAID?'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipPill(label: 'I paid', selected: _iPaid, onTap: () => setState(() => _iPaid = true)),
            ChoiceChipPill(label: 'Someone else', selected: !_iPaid, onTap: () => setState(() => _iPaid = false)),
          ],
        ),
        if (_iPaid) ...[
          _label(c, 'FROM'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final a in store.moneyAccounts) ChoiceChipPill(label: a.name, selected: _account == a.id, onTap: () => setState(() => _account = a.id))],
          ),
        ] else ...[
          const SizedBox(height: 10),
          _Field(
            child: TextField(
              controller: _payer,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              style: ts(15, 600, c.text),
              decoration: InputDecoration(border: InputBorder.none, hintText: 'Their name', hintStyle: ts(15, 500, c.muted)),
            ),
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [for (final n in names) ChoiceChipPill(label: n, selected: _payerName.toLowerCase() == n.toLowerCase(), onTap: () => setState(() => _payer.text = n))],
            ),
          ],
        ],
        _label(
          c,
          'YOUR PART IS',
          trailing: GestureDetector(
            onTap: () async {
              final made = await showNewCategorySheet(context, income: false);
              if (made != null && mounted) setState(() => _category = made.id);
            },
            child: Text('+ New category', style: ts(13, 700, c.link)),
          ),
        ),
        CategoryPages(categories: store.categoriesFor(income: false), selected: main?.id, onPick: (id) => setState(() => _category = id)),
        if (main != null)
          SubcategoryRow(
            main: main,
            selected: _category,
            onPick: (id) => setState(() => _category = id),
            onAdd: () async {
              final made = await showNewCategorySheet(context, income: false, parent: main);
              if (made != null && mounted) setState(() => _category = made.id);
            },
          ),
        _next(
          c,
          _billProblem(),
          () => setState(() {
            _step = 1;
            _typing = null;
          }),
        ),
      ],
    );
  }

  Widget _peopleStep(KaasiColors c) {
    final r = _split();
    final all = _everyone;
    final shareOf = {for (var i = 0; i < all.length; i++) all[i].$2: r.shares[i]};
    final known = {for (final e in all) e.$1.toLowerCase()};
    final names = store.loanNameSuggestions('').where((n) => !known.contains(n.toLowerCase())).take(4).toList();
    Widget row(_Person p, {String? fixed, String? tag}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _PersonRow(
        person: p,
        fixedName: fixed,
        tag: tag,
        amounts: _amounts,
        share: shareOf[p] == null ? null : _m(shareOf[p]!),
        typing: _typing == p,
        onType: () => _type(p),
        onNameTap: _closeKeypad,
        onChanged: () => setState(() {}),
        onRemove: fixed != null ? null : () => _remove(p),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row(_you, fixed: 'You'),
        if (!_iPaid) row(_payerRow, fixed: _payerName, tag: 'paid'),
        for (final p in _people) row(p),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipPill(label: '+ Add person', selected: false, onTap: _add),
            for (final n in names) ChoiceChipPill(label: '+ $n', selected: false, onTap: () => _add(n)),
          ],
        ),
        const SizedBox(height: 12),
        KaasiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Each person had a different amount', style: ts(14, 700, c.text))),
                  const SizedBox(width: 8),
                  KaasiSwitch(value: _amounts, onChanged: (v) => setState(() => _amounts = v)),
                ],
              ),
              const SizedBox(height: 6),
              if (!_amounts)
                Text('${_m(_bill)} shared equally between ${all.length}.', style: ts(13, 500, c.muted))
              else if (r.subtotal == 0)
                Text('Type what each person had. Tax and service are then added on in proportion.', style: ts(13, 500, c.muted, height: 1.35))
              else ...[
                Divider(height: 18, color: c.border),
                _sum(c, 'What they had', _m(r.subtotal)),
                if (r.difference != 0)
                  _sum(
                    c,
                    r.difference > 0 ? 'Tax, service and fees' : 'Discount',
                    '${r.difference > 0 ? '+' : '−'}${_m(r.difference.abs())}',
                    color: r.difference > 0 ? c.warn : c.pos,
                  ),
                _sum(c, 'Bill total', _m(_bill), bold: true),
                if (r.difference != 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      r.difference > 0
                          ? 'The ${_m(r.difference)} is shared in proportion: whoever had more pays more of it.'
                          : 'The ${_m(-r.difference)} is taken off in proportion: whoever had more gets more off.',
                      style: ts(12, 500, c.muted, height: 1.35),
                    ),
                  ),
              ],
            ],
          ),
        ),
        _next(
          c,
          _peopleProblem(r),
          () => setState(() {
            _step = 2;
            _typing = null;
          }),
        ),
      ],
    );
  }

  Widget _sum(KaasiColors c, String k, String v, {Color? color, bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(k, style: ts(14, bold ? 700 : 500, bold ? c.text : c.muted))),
        Text(v, style: ts(14, bold ? 800 : 700, color ?? c.text)),
      ],
    ),
  );

  Widget _checkStep(KaasiColors c) {
    final r = _split();
    final all = _everyone;
    final cat = store.category(_category);
    final account = store.accounts.where((a) => a.id == _account).firstOrNull?.name ?? 'Your account';
    final mine = r.shares.first;
    final owers = [for (var i = 1; i < all.length; i++) (all[i].$1, r.shares[i])];
    final same = owers.length > 1 && owers.every((o) => o.$2 == owers.first.$2);
    String list(List<String> n) => n.length == 1 ? n.first : '${n.take(n.length - 1).join(', ')} and ${n.last}';
    final spending = cat == null ? 'your spending' : 'your ${cat.name} spending';

    Widget does(String icon, Color color, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ts(14, 500, c.text, height: 1.4))),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          key: _receipt,
          child: _Receipt(
            title: _title.text.trim().isEmpty ? 'Bill' : _title.text.trim(),
            date: _entry?.date ?? _det?.at ?? DateTime.now(),
            total: _m(_bill),
            people: [
              for (var i = 0; i < all.length; i++)
                (
                  name: all[i].$1,
                  pays: _m(r.shares[i]),
                  paid: _iPaid ? i == 0 : i == 1,
                  note: (_iPaid ? i == 0 : i == 1) ? null : (_iPaid ? 'Owes you' : (i == 0 ? 'I owe $_payerName' : 'Owes $_payerName')),
                  had: _amounts ? _m(all[i].$2.cents) : null,
                  extra: _amounts && r.difference != 0 ? r.shares[i] - all[i].$2.cents : null,
                ),
            ],
            had: _amounts ? _m(r.subtotal) : null,
            difference: _amounts ? r.difference : 0,
            money: _m,
          ),
        ),
        _label(c, 'WHAT KAASI WILL DO'),
        KaasiCard(
          child: Column(
            children: [
              if (_iPaid) ...[
                does(
                  ms('account_balance'),
                  c.muted,
                  _fixed ? '$account already paid the whole ${_m(_bill)}. That stays as it is.' : '$account goes down by ${_m(_bill)}, the whole bill.',
                ),
                does(cat?.icon ?? ms('payments'), c.warn, mine > 0 ? 'Only your ${_m(mine)} counts as $spending.' : 'None of it counts as your spending.'),
                if (owers.isNotEmpty)
                  does(
                    ms('handshake'),
                    c.pos,
                    '${same ? '${list([for (final o in owers) o.$1])} each owe you ${_m(owers.first.$2)}' : owers.map((o) => '${o.$1} owes you ${_m(o.$2)}').join(', ')}. You\'ll find them in Accounts.',
                  ),
              ] else ...[
                does(ms('account_balance'), c.muted, 'None of your accounts change now. $_payerName paid.'),
                does(cat?.icon ?? ms('payments'), c.warn, 'Your ${_m(mine)} counts as $spending.'),
                does(ms('handshake'), c.warn, 'You owe $_payerName ${_m(mine)}. When you pay it back, record it in Accounts.'),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),
        PillButton(label: 'Share the bill', icon: ms('share'), primary: false, onTap: () => _share(r)),
        const SizedBox(height: 10),
        PillButton(label: 'Save split', onTap: () => _save(r)),
        if (_fixed)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '${_title.text.isEmpty ? 'This payment' : _title.text} · ${DateFormat('d MMM').format(_entry?.date ?? _det!.at)}',
              textAlign: TextAlign.center,
              style: ts(12, 500, c.muted),
            ),
          ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.person,
    required this.fixedName,
    required this.tag,
    required this.amounts,
    required this.share,
    required this.typing,
    required this.onType,
    required this.onNameTap,
    required this.onChanged,
    required this.onRemove,
  });
  final _Person person;

  /// Shown instead of a name box.
  final String? fixedName;
  final String? tag;
  final bool amounts;
  final String? share;
  final bool typing;
  final VoidCallback onType;
  final VoidCallback onNameTap;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<KaasiStore>();
    final name = (fixedName ?? person.name.text).trim();
    final you = fixedName == 'You';
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: you ? c.accentTint : c.surface2,
            child: Text(name.isEmpty ? '?' : name[0].toUpperCase(), style: ts(14, 800, you ? c.link : c.text)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (fixedName != null)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: fixedName, style: ts(15, 700, c.text)),
                        if (tag != null) TextSpan(text: '  $tag', style: ts(12, 700, c.muted)),
                      ],
                    ),
                  )
                else
                  TextField(
                    controller: person.name,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => onChanged(),
                    onTap: onNameTap,
                    style: ts(15, 700, c.text),
                    decoration: InputDecoration(isDense: true, border: InputBorder.none, contentPadding: EdgeInsets.zero, hintText: 'Name', hintStyle: ts(15, 600, c.muted)),
                  ),
              ],
            ),
          ),
          if (amounts)
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 96, maxWidth: 170),
              child: _CalcBox(label: 'had', text: person.amount, symbol: store.currency.symbol, active: typing, onTap: onType),
            ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove',
              onPressed: onRemove,
              icon: AppIcon(ms('close'), size: 16, color: c.muted),
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

/// A keypad amount: what was typed, with its total under it while summing.
class _CalcBox extends StatelessWidget {
  const _CalcBox({required this.label, required this.text, required this.symbol, required this.active, required this.onTap, this.big = false});
  final String label;
  final String text;
  final String symbol;
  final bool active;
  final bool big;
  final VoidCallback onTap;

  static String _pretty(String raw) {
    final f = NumberFormat('#,##0');
    return raw.splitMapJoin(
      RegExp(r'\d+'),
      onMatch: (m) => (m.start > 0 && raw[m.start - 1] == '.') ? m[0]! : f.format(int.parse(m[0]!)),
      onNonMatch: (s) => s.replaceAll('+', ' + ').replaceAll('×', ' × '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final summing = text.contains(RegExp('[+×]'));
    final v = calcValue(text);
    final shown = Text(
      text.isEmpty ? (big ? '0' : label) : _pretty(text),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: big ? TextAlign.start : TextAlign.end,
      style: big ? ts(30, 800, text.isEmpty ? c.muted.withValues(alpha: 0.5) : c.text, spacing: -0.6) : ts(16, 800, text.isEmpty ? c.muted.withValues(alpha: 0.6) : c.text),
    );
    final total = summing && v != null ? Text('= ${NumberFormat('#,##0.##').format(v)}', style: ts(12, 700, c.link)) : null;
    return Semantics(
      button: true,
      label: '$label${text.isEmpty ? '' : ', $text'}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: big ? const EdgeInsets.fromLTRB(16, 12, 16, 12) : const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: big ? c.surface : (active ? c.accentTint : c.surface2),
            borderRadius: BorderRadius.circular(big ? 18 : 12),
            border: Border.all(color: active ? c.link : c.border, width: active ? 2 : 1),
          ),
          child: big
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: ts(12, 700, c.muted)),
                    const SizedBox(height: 2),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('$symbol ', style: ts(18, 700, c.muted)),
                        Expanded(child: shown),
                      ],
                    ),
                    ?total,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: shown),
                    ?total,
                  ],
                ),
        ),
      ),
    );
  }
}

typedef _ReceiptPerson = ({String name, String pays, bool paid, String? note, String? had, int? extra});

/// The split as a bill, to show and to share as a picture.
class _Receipt extends StatelessWidget {
  const _Receipt({required this.title, required this.date, required this.total, required this.people, required this.had, required this.difference, required this.money});
  final String title;
  final DateTime date;
  final String total;
  final List<_ReceiptPerson> people;

  /// What everyone had, when amounts were given.
  final String? had;
  final int difference;
  final String Function(int) money;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget line(String k, String v, {bool bold = false, Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(k, style: ts(13, bold ? 700 : 500, bold ? c.text : c.muted))),
          Text(v, style: ts(13, bold ? 800 : 600, color ?? c.text)),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(18, 800, c.text)),
                      Text(DateFormat('EEE, d MMM y').format(date), style: ts(12, 500, c.muted)),
                    ],
                  ),
                ),
                Text(total, style: ts(18, 800, c.text)),
              ],
            ),
          ),
          for (final p in people)
            Container(
              margin: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, 800, c.text)),
                                ),
                                if (p.paid) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(6)),
                                    child: Text('PAID', style: ts(10, 800, c.link)),
                                  ),
                                ],
                              ],
                            ),
                            if (p.note != null) Text(p.note!, style: ts(12, 500, c.muted)),
                          ],
                        ),
                      ),
                      Text(p.pays, style: ts(20, 800, c.text, spacing: -0.4)),
                    ],
                  ),
                  if (p.had != null) ...[
                    Divider(height: 16, color: c.border),
                    Text(
                      p.extra == null || p.extra == 0 ? 'Had ${p.had}' : 'Had ${p.had} · ${p.extra! > 0 ? 'tax and service +${money(p.extra!)}' : 'discount −${money(-p.extra!)}'}',
                      style: ts(12, 500, c.muted),
                    ),
                  ],
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Column(
              children: [
                if (had != null) line('What everyone had', had!),
                if (difference != 0) line(difference > 0 ? 'Tax, service and fees' : 'Discount', '${difference > 0 ? '+' : '−'}${money(difference.abs())}'),
                if (had == null) line('Shared equally between ${people.length}', ''),
                line('Total', total, bold: true),
                const SizedBox(height: 10),
                Text('Split with Kaasi', style: ts(11, 600, c.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
