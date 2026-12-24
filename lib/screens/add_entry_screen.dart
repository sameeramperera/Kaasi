import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/category_split.dart';
import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../data/goal.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/amount_keypad.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import '../widgets/layout.dart';
import '../data/bill_parser.dart';
import '../platform/platform.dart';
import 'entry_view.dart';
import 'new_category_sheet.dart';

class AddEntryScreen extends StatefulWidget {
  const AddEntryScreen({super.key, this.kind = EntryKind.expense, this.editing, this.bill});
  final EntryKind kind;
  final Entry? editing;

  final ScannedBill? bill;

  @override
  State<AddEntryScreen> createState() => _AddEntryScreenState();
}

class _AddEntryScreenState extends State<AddEntryScreen> with WidgetsBindingObserver {
  late EntryKind _kind = widget.editing?.kind ?? widget.kind;
  String _amount = '';
  bool _keypad = true;
  String _fee = '';
  bool _feeOn = false;
  bool _typingFee = false;
  final _note = TextEditingController();
  final _noteFocus = FocusNode();
  final _noteKey = GlobalKey();

  final _party = TextEditingController();
  final _partyFocus = FocusNode();
  final _chargeKey = GlobalKey();
  Timer? _keyboardSettled;
  String? _categoryId;

  /// Split between categories: each part holds one, with the amount typed or worked out from the rest.
  bool _split = false;
  final List<_Part> _parts = [];
  late String _from;
  late String _to;

  /// A transfer into a goal rather than an account.
  String? _toGoal;
  int _swaps = 0;
  bool _showSumTip = false;
  DateTime _date = DateTime.now();

  List<Category> get _cats => context.read<KaasiStore>().categoriesFor(income: _kind == EntryKind.income);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _categoryId = _cats.first.id;
    final store = context.read<KaasiStore>();
    _from = store.defaultAccountId();
    _to = store.defaultAccountId(1);
    // Shown once, the first time.
    _showSumTip = !store.seenSumTip;
    store.markSumTipSeen();
    final bill = widget.bill;
    if (bill != null) {
      final t = bill.reading.total;
      if (t != null) _amount = plainAmount(t);
      _keypad = t == null;
      final d = bill.reading.date;
      if (d != null) _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute);
      _categoryId = store.suggestCategoryForBill(bill.reading.merchant, bill.lines) ?? _categoryId;
      _party.text = bill.reading.merchant ?? '';
    }
    final e = widget.editing;
    if (e != null) {
      final a = plainAmount(e.amount);
      _amount = a.contains('.') ? a.replaceAll(RegExp(r'0$'), '') : a;
      _keypad = false;
      _categoryId = e.categoryId ?? _categoryId;
      if (e.isSplit) {
        _split = true;
        for (final p in e.splits) {
          _parts.add(_Part(p.categoryId)..typed = p.amount);
        }
        _syncParts();
      }
      _from = e.accountId;
      _to = e.toAccountId ?? (e.accountId == _to ? _from : _to);
      _toGoal = e.toGoalId;
      _date = e.date;
      _note.text = e.note;
      // A title that is only the category's name was never typed.
      if (e.kind != EntryKind.transfer && e.title != store.category(e.categoryId)?.name) _party.text = e.title;
    }
    _partyFocus.addListener(() {
      if (_partyFocus.hasFocus) _keypad = false;
      setState(() {});
    });
    _noteFocus.addListener(() {
      if (_noteFocus.hasFocus) {
        _keypad = false;
        // If the keyboard is still opening, didChangeMetrics scrolls again.
        Future.delayed(const Duration(milliseconds: 250), _showNote);
      }
      setState(() {});
    });
  }

  void _showNote() {
    if (!mounted || !_noteFocus.hasFocus) return;
    _reveal(_noteKey);
  }

  void _reveal(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null || !ctx.mounted) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 1,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  // The keyboard opens over several frames; scroll once it settles.
  @override
  void didChangeMetrics() {
    _keyboardSettled?.cancel();
    _keyboardSettled = Timer(const Duration(milliseconds: 120), _showNote);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _keyboardSettled?.cancel();
    _note.dispose();
    _noteFocus.dispose();
    _party.dispose();
    _partyFocus.dispose();
    for (final p in _parts) {
      p.ctl.dispose();
    }
    super.dispose();
  }

  void _setKind(EntryKind k) => setState(() {
    if (_split) _stopSplit();
    _kind = k;
    if (k != EntryKind.transfer) _categoryId = _cats.first.id;
  });

  void _closeInputs() {
    _noteFocus.unfocus();
    _partyFocus.unfocus();
    if (_keypad) setState(() => _keypad = false);
  }

  void _openKeypad({bool fee = false}) {
    _noteFocus.unfocus();
    _partyFocus.unfocus();
    setState(() {
      _keypad = true;
      _typingFee = fee;
    });
    if (fee) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(_chargeKey));
  }

  void _addCharge() {
    _feeOn = true;
    _openKeypad(fee: true);
  }

  void _removeCharge() => setState(() {
    _feeOn = false;
    _fee = '';
    _typingFee = false;
  });

  static double? _parse(String t) => parseAmount(t.replaceAll(RegExp(r'[+×.]$'), ''));

  double? get _value => _parse(_amount);

  double get _feeValue => _feeOn ? (_parse(_fee) ?? 0) : 0;

  bool get _valid {
    final v = _value;
    if (v == null || v <= 0) return false;
    if (_feeOn && _fee.isNotEmpty && _parse(_fee) == null) return false;
    if (_kind == EntryKind.income && _feeValue >= v) return false;
    if (_kind == EntryKind.transfer) return _toGoal != null || _from != _to;
    if (_split) return _parts.isNotEmpty && _partAmounts.every((a) => a > 0) && _left.abs() < 0.005;
    return _categoryId != null;
  }

  int get _decimals => context.read<KaasiStore>().currency.decimals;

  List<double> get _partAmounts => fillShares(_value ?? 0, [for (final p in _parts) p.typed], decimals: _decimals);

  /// What the parts still need to add up to the total; negative when they go over.
  double get _left => (_value ?? 0) - _partAmounts.fold<double>(0, (t, a) => t + a);

  List<CategoryShare> get _shares {
    if (!_split) return const [];
    final a = _partAmounts;
    return [for (var i = 0; i < _parts.length; i++) CategoryShare(_parts[i].id, a[i])];
  }

  /// Parts you haven't typed follow the total and each other; the one being typed in is left alone.
  void _syncParts({_Part? editing}) {
    final a = _partAmounts;
    for (var i = 0; i < _parts.length; i++) {
      if (_parts[i] == editing) continue;
      _parts[i].ctl.text = a[i] > 0 || _parts[i].typed != null ? plainAmount(a[i], decimals: _decimals) : '';
    }
  }

  void _startSplit() {
    if (_categoryId == null) return;
    _closeInputs();
    setState(() {
      _split = true;
      _parts
        ..clear()
        ..add(_Part(_categoryId!));
      _syncParts();
    });
  }

  void _stopSplit() {
    // The biggest part stays as the one category.
    final a = _partAmounts;
    if (_parts.isNotEmpty) {
      var best = 0;
      for (var i = 1; i < a.length; i++) {
        if (a[i] > a[best]) best = i;
      }
      _categoryId = _parts[best].id;
    }
    for (final p in _parts) {
      p.ctl.dispose();
    }
    _parts.clear();
    _split = false;
  }

  void _typedPart(_Part p, String text) {
    final v = text.trim().isEmpty ? null : parseAmount(text);
    setState(() {
      p.typed = v;
      _syncParts(editing: p);
    });
  }

  /// Taking out the last category leaves split mode.
  void _removePart(_Part p) {
    setState(() {
      _parts.remove(p);
      p.ctl.dispose();
      if (_parts.isEmpty) {
        _split = false;
      } else {
        _syncParts();
      }
    });
  }

  Future<void> _save() async {
    final store = context.read<KaasiStore>();
    final v = _value!;
    final e = widget.editing;
    final changes = store.balanceChanges(
      kind: _kind,
      amount: v,
      accountId: _from,
      toAccountId: _kind == EntryKind.transfer && _toGoal == null ? _to : null,
      fee: e == null ? _feeValue : 0,
      replacing: e,
    );
    if (!await confirmOverdraw(context, store, changes) || !mounted) return;
    if (e != null) {
      // Keep the entry's time of day; only the day may change.
      store.updateEntry(
        e.id,
        kind: _kind,
        amount: v,
        accountId: _from,
        toAccountId: _kind == EntryKind.transfer && _toGoal == null ? _to : null,
        toGoalId: _kind == EntryKind.transfer ? _toGoal : null,
        categoryId: _kind == EntryKind.transfer ? null : (_split ? _parts.first.id : _categoryId),
        splits: _shares,
        note: _note.text.trim(),
        date: DateTime(_date.year, _date.month, _date.day, e.date.hour, e.date.minute),
        // Empty goes back to the category's name; a transfer keeps its title.
        title: _kind == EntryKind.transfer ? null : _party.text.trim(),
      );
      Navigator.of(context).pop();
      showToast(context, 'Changes saved.');
      return;
    }
    final at = DateTime(_date.year, _date.month, _date.day, DateTime.now().hour, DateTime.now().minute);
    final ids = store.addEntry(
      kind: _kind,
      amount: v,
      accountId: _from,
      toAccountId: _kind == EntryKind.transfer && _toGoal == null ? _to : null,
      toGoalId: _kind == EntryKind.transfer ? _toGoal : null,
      categoryId: _kind == EntryKind.transfer ? null : (_split ? _parts.first.id : _categoryId),
      splits: _shares,
      note: _note.text.trim(),
      date: at,
      fee: _feeValue,
      title: _kind == EntryKind.transfer ? (widget.bill?.reading.merchant ?? '') : _party.text.trim(),
      auto: widget.bill != null,
    );
    final what = switch (_kind) {
      EntryKind.income => 'Income',
      EntryKind.transfer => 'Transfer',
      _ => 'Expense',
    };
    Navigator.of(context).pop();
    final f = _feeValue;
    showToast(
      context,
      f > 0 ? '$what of ${store.money(v)} saved, with a ${store.money(f)} charge.' : '$what of ${store.money(v)} saved.',
      onUndo: () => store.undoAdd(ids),
    );
  }

  Future<void> _confirmDelete() async {
    _closeInputs();
    final store = context.read<KaasiStore>();
    final e = widget.editing!;
    if (!await confirmEntryDelete(context, e) || !mounted) return;
    store.deleteEntry(e.id);
    Navigator.of(context).pop();
    showToast(context, 'Entry deleted.');
  }

  Future<void> _pickAccount(bool from) async {
    _closeInputs();
    final store = context.read<KaasiStore>();
    final current = from ? _from : (_toGoal != null ? 'goal:$_toGoal' : _to);
    final picked = await showKaasiSheet<String>(context, (ctx) {
      final c = ctx.c;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            from ? (_kind == EntryKind.income ? 'Received into' : (_kind == EntryKind.transfer ? 'Move from' : 'Paid from')) : 'Move to',
            style: ts(19, 800, c.text),
          ),
          const SizedBox(height: 8),
          for (final a in store.moneyAccounts)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: IconTile(icon: a.icon, swatch: c.swatch(a.hue), size: 40, iconSize: 20, radius: 13),
              title: Text(a.name, style: ts(15, 700, c.text)),
              subtitle: Text(store.money(a.balance), style: ts(12, 500, c.muted)),
              trailing: current == a.id ? AppIcon(ms('check'), color: c.link) : null,
              onTap: () => Navigator.of(ctx).pop(a.id),
            ),
          // Money can go into a goal too.
          if (!from && _kind == EntryKind.transfer && store.goals.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
              child: Text('GOALS', style: ts(12, 700, c.muted)),
            ),
            for (final g in store.goals)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: IconTile(icon: ms(g.icon), swatch: c.swatch(g.hue), size: 40, iconSize: 20, radius: 13),
                title: Text(g.name, style: ts(15, 700, c.text)),
                subtitle: Text('${store.money(store.goalView(g).saved)} of ${store.money(g.target)}', style: ts(12, 500, c.muted)),
                trailing: current == 'goal:${g.id}' ? AppIcon(ms('check'), color: c.link) : null,
                onTap: () => Navigator.of(ctx).pop('goal:${g.id}'),
              ),
          ],
        ],
      );
    });
    if (picked == null) return;
    setState(() {
      if (picked.startsWith('goal:')) {
        _toGoal = picked.substring(5);
        return;
      }
      if (!from) _toGoal = null;
      // Picking the account on the other side swaps them.
      if (_kind == EntryKind.transfer && picked == (from ? _to : _from)) {
        _swapAccounts();
      } else if (from) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
  }

  void _swapAccounts() {
    // A goal can only be the destination.
    if (_toGoal != null) return;
    _swaps++;
    final f = _from;
    _from = _to;
    _to = f;
  }

  Future<void> _pickDate() async {
    _closeInputs();
    final d = await showKaasiDatePicker(context, initial: _date, last: DateTime.now());
    if (d != null) setState(() => _date = d);
  }

  String? _chargeSummary(KaasiStore store) {
    final v = _value, f = _feeValue;
    if (v == null || v <= 0 || f <= 0) return null;
    return switch (_kind) {
      EntryKind.income => f >= v ? 'The charge is more than the income.' : 'You keep ${store.money(v - f)} after the charge.',
      EntryKind.transfer => '${store.account(_from).name} pays ${store.money(v + f)} in total.',
      _ => 'You pay ${store.money(v + f)} in total.',
    };
  }

  String get _dateLabel => dayLabel(_date, pattern: 'EEE, d MMM', otherYear: 'd MMM yyyy', dated: true);

  void _typeKey(String k) {
    final d = context.read<KaasiStore>().currency.decimals;
    setState(() {
      _typingFee ? _fee = applyAmountKey(_fee, k, decimals: d) : _amount = applyAmountKey(_amount, k, decimals: d);
      if (_split) _syncParts();
    });
  }

  void _clearAmount() => setState(() {
    _typingFee ? _fee = '' : _amount = '';
    if (_split) _syncParts();
  });

  Future<void> _newCategory({Category? parent}) async {
    _closeInputs();
    final made = await showNewCategorySheet(context, income: _kind == EntryKind.income, parent: parent);
    if (made != null && mounted) _pickCategory(made.id);
  }

  void _pickCategory(String id) {
    _closeInputs();
    setState(() {
      _categoryId = id;
      if (!_split) return;
      // Tapping a category adds it to the split; tapping it again takes it out.
      final had = _parts.where((p) => p.id == id).firstOrNull;
      if (had == null) {
        _parts.add(_Part(id));
      } else {
        _parts.remove(had);
        had.ctl.dispose();
        if (_parts.isEmpty) _split = false;
      }
      _syncParts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final tr = _kind == EntryKind.transfer;
    final saveLabel = widget.editing != null
        ? 'Save changes'
        : switch (_kind) {
            EntryKind.income => 'Save income',
            EntryKind.transfer => 'Save transfer',
            _ => 'Save expense',
          };
    final fromLabel = _kind == EntryKind.income ? 'Received into' : 'Paid from';
    final summing = _amount.contains(RegExp('[+×]')) && _value != null;
    final main = store.mainCategory(_categoryId);
    final dateTile = _DetailTile(icon: ms('calendar_today'), swatch: c.swatch(Hue.blue), label: 'Date', value: _dateLabel, onTap: _pickDate);

    // Back closes the keypad first.
    return PopScope(
      canPop: !_keypad || isDesktop(context),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _keypad) setState(() => _keypad = false);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _TopBar(title: widget.editing == null ? 'New entry' : 'Edit entry', onDelete: widget.editing == null ? null : _confirmDelete),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  children: [
                    if (widget.bill != null) ...[_BillBanner(bill: widget.bill!), const SizedBox(height: 14)],
                    Segmented<EntryKind>(
                      options: const {EntryKind.expense: 'Expense', EntryKind.income: 'Income', EntryKind.transfer: 'Transfer'},
                      value: _kind,
                      onChanged: _setKind,
                    ),
                    if (!tr) ...[
                      const SizedBox(height: 16),
                      _PartyField(
                        controller: _party,
                        focus: _partyFocus,
                        income: _kind == EntryKind.income,
                        onChanged: () => setState(() {}),
                        onDone: () => isDesktop(context) ? _partyFocus.unfocus() : _openKeypad(),
                      ),
                    ],
                    const SizedBox(height: 22),
                    _AmountDisplay(text: _amount, symbol: store.currency.symbol, active: _keypad && !_typingFee, onTap: _openKeypad),
                    if (summing || _showSumTip)
                      _SumHint(
                        summing
                            ? '= ${store.money(_value!)}'
                            : isDesktop(context)
                            ? 'Type the amount · + and * add up · Enter saves'
                            : 'Use + and × to add up, e.g. 1000+250',
                      ),
                    if (tr) ...[
                      const SizedBox(height: 18),
                      _TransferCard(
                        from: store.account(_from),
                        to: _toGoal == null ? store.account(_to) : null,
                        toGoal: _toGoal == null ? null : store.goals.where((g) => g.id == _toGoal).map(store.goalView).firstOrNull,
                        amount: _value,
                        fee: _feeValue,
                        onPickFrom: () => _pickAccount(true),
                        onPickTo: () => _pickAccount(false),
                        onSwap: () => setState(_swapAccounts),
                        swaps: _swaps,
                      ),
                      const SizedBox(height: 10),
                      dateTile,
                    ] else ...[
                      const SizedBox(height: 18),
                      CategoryHeader(onNew: _newCategory),
                      CategoryPages(categories: _cats, selected: main?.id, onPick: _pickCategory),
                      if (main != null)
                        SubcategoryRow(
                          main: main,
                          selected: _categoryId,
                          onPick: _pickCategory,
                          onAdd: () => _newCategory(parent: main),
                        ),
                      const SizedBox(height: 12),
                      if (_split)
                        _SplitCard(
                          parts: _parts,
                          amounts: _partAmounts,
                          left: _left,
                          total: _value,
                          onTyped: _typedPart,
                          onRemove: _removePart,
                          onStop: () => setState(_stopSplit),
                          onFocus: _closeInputs,
                        )
                      else
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: _startSplit,
                            icon: AppIcon(ms('call_split'), size: 18, color: c.link),
                            label: Text('Split between categories', style: ts(14, 700, c.link)),
                          ),
                        ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _DetailTile(
                              icon: store.account(_from).icon,
                              swatch: c.swatch(store.account(_from).hue),
                              label: fromLabel,
                              value: store.account(_from).name,
                              onTap: () => _pickAccount(true),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: dateTile),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (widget.editing == null)
                      _ChargeRow(
                        key: _chargeKey,
                        on: _feeOn,
                        text: _fee,
                        typing: _keypad && _typingFee,
                        symbol: store.currency.symbol,
                        summary: _chargeSummary(store),
                        onAdd: _addCharge,
                        onEdit: () => _openKeypad(fee: true),
                        onRemove: _removeCharge,
                      ),
                    const SizedBox(height: 12),
                    _NoteField(key: _noteKey, controller: _note, focus: _noteFocus, onChanged: () => setState(() {})),
                  ],
                ),
              ),
              // Desktop: the keyboard types the amount (Enter saves).
              if (isDesktop(context)) ...[
                AmountKeypad(showPad: false, onKey: _typeKey, onClear: _clearAmount, onDone: () => _typingFee ? _closeInputs() : (_valid ? _save() : null)),
                _SaveButton(label: saveLabel, onTap: _valid ? _save : null),
              ] else if (_keypad)
                AmountKeypad(onKey: _typeKey, onClear: _clearAmount, onDone: _closeInputs)
              else
                _SaveButton(label: saveLabel, onTap: _valid ? _save : null),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onDelete});
  final String title;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          RoundIconButton(icon: ms('close'), label: 'Close', onTap: () => Navigator.of(context).pop()),
          Expanded(
            child: Center(child: Text(title, style: ts(17, 700, c.text))),
          ),
          if (onDelete case final delete?)
            RoundIconButton(icon: ms('delete'), label: 'Delete entry', foreground: c.warn, onTap: delete)
          else
            const SizedBox(width: 44),
        ],
      ),
    );
  }
}

class _SumHint extends StatelessWidget {
  const _SumHint(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: ts(12, 500, c.muted)),
      ),
    );
  }
}

/// One line until it has focus or text, then a few lines.
class _NoteField extends StatelessWidget {
  const _NoteField({super.key, required this.controller, required this.focus, required this.onChanged});
  final TextEditingController controller;
  final FocusNode focus;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final open = focus.hasFocus || controller.text.isNotEmpty;
    return GestureDetector(
      onTap: focus.requestFocus,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.fromLTRB(16, open ? 14 : 0, 16, open ? 10 : 0),
        constraints: BoxConstraints(minHeight: open ? 120 : 52),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(open ? 22 : 26),
          border: Border.all(color: focus.hasFocus ? c.link : c.border, width: focus.hasFocus ? 1.5 : 1),
          boxShadow: c.shadow,
        ),
        child: Row(
          crossAxisAlignment: open ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [
            Padding(
              padding: EdgeInsets.only(top: open ? 2 : 0),
              child: AppIcon(ms('edit_note'), size: 20, color: focus.hasFocus ? c.link : c.muted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focus,
                minLines: open ? 3 : 1,
                maxLines: open ? 6 : 1,
                maxLength: 300,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => onChanged(),
                style: ts(15, 500, c.text, height: 1.4),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  counterText: '',
                  contentPadding: EdgeInsets.zero,
                  hintText: open ? 'What was it for? Who with?' : 'Add a note',
                  hintStyle: ts(15, 500, c.muted, height: 1.4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
    child: SizedBox(
      width: double.infinity,
      child: PillButton(label: label, height: 58, onTap: onTap),
    ),
  );
}

class _PartyField extends StatelessWidget {
  const _PartyField({required this.controller, required this.focus, required this.income, required this.onChanged, required this.onDone});
  final TextEditingController controller;
  final FocusNode focus;
  final bool income;
  final VoidCallback onChanged;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final on = focus.hasFocus;
    final label = income ? 'Received from' : 'Paid to';
    final hints = on ? store.partySuggestions(controller.text, income: income) : const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: focus.requestFocus,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: on ? c.link : c.border, width: on ? 1.5 : 1),
              boxShadow: c.shadow,
            ),
            child: Row(
              children: [
                AppIcon(ms(income ? 'person' : 'storefront'), size: 20, color: on ? c.link : c.muted),
                const SizedBox(width: 12),
                Text(label, style: ts(14, 600, c.muted)),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: controller,
                    focusNode: focus,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => onChanged(),
                    onSubmitted: (_) => onDone(),
                    textAlign: TextAlign.end,
                    style: ts(15, 700, c.text),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      counterText: '',
                      contentPadding: EdgeInsets.zero,
                      hintText: income ? 'Person or company' : 'Shop or person',
                      hintStyle: ts(15, 500, c.muted),
                    ),
                  ),
                ),
                if (controller.text.isNotEmpty && on) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () {
                      controller.clear();
                      onChanged();
                    },
                    child: Semantics(
                      button: true,
                      label: 'Clear',
                      child: AppIcon(ms('close'), size: 18, color: c.muted),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (hints.isNotEmpty) ...[
          const SizedBox(height: 8),
          // Inside the field's tap region, so a mouse click doesn't close it first.
          TextFieldTapRegion(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final h in hints)
                  ChoiceChipPill(
                    label: h,
                    selected: false,
                    onTap: () {
                      controller.value = TextEditingValue(
                        text: h,
                        selection: TextSelection.collapsed(offset: h.length),
                      );
                      onChanged();
                      onDone();
                    },
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AmountDisplay extends StatefulWidget {
  const _AmountDisplay({required this.text, required this.symbol, required this.active, required this.onTap});
  final String text;
  final String symbol;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_AmountDisplay> createState() => _AmountDisplayState();
}

class _AmountDisplayState extends State<_AmountDisplay> with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat();

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  static String _pretty(String raw) {
    final f = NumberFormat('#,##0');
    return raw.splitMapJoin(
      RegExp(r'\d+'),
      onMatch: (m) {
        final before = m.start > 0 ? raw[m.start - 1] : '';
        return before == '.' ? m[0]! : f.format(int.parse(m[0]!));
      },
      onNonMatch: (s) => s.replaceAll('+', ' + ').replaceAll('×', ' × '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final empty = widget.text.isEmpty;
    final size = widget.text.length > 14 ? 34.0 : (widget.text.length > 9 ? 44.0 : 54.0);
    return Semantics(
      button: true,
      label: 'Amount${empty ? '' : ', ${widget.text}'}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Column(
          children: [
            Text('Amount', style: ts(13, 600, c.muted)),
            const SizedBox(height: 4),
            SizedBox(
              height: 72,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(widget.symbol, style: ts(26, 700, c.muted)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(empty ? '' : _pretty(widget.text), maxLines: 1, style: ts(size, 800, c.text, spacing: -1.5)),
                    ),
                  ),
                  if (widget.active)
                    FadeTransition(
                      opacity: _blink.drive(
                        TweenSequence([TweenSequenceItem(tween: ConstantTween(1.0), weight: 1), TweenSequenceItem(tween: ConstantTween(0.0), weight: 1)]),
                      ),
                      child: Container(
                        width: 3,
                        height: size * 0.9,
                        margin: const EdgeInsets.only(left: 3),
                        decoration: BoxDecoration(color: c.link, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TransferCard extends StatelessWidget {
  const _TransferCard({
    required this.from,
    required this.to,
    this.toGoal,
    required this.amount,
    required this.fee,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
    required this.swaps,
  });
  final Account from;
  final Account? to;

  /// Instead of [to]: the goal the money goes into.
  final Goal? toGoal;
  final double? amount;
  final double fee;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onSwap;
  final int swaps;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final v = (amount ?? 0) > 0 && from.id != to?.id ? amount! : null;

    Widget slot(String label, String icon, Hue hue, String name, double balance, VoidCallback onTap, double? after) => Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Row(
            children: [
              IconTile(icon: icon, swatch: c.swatch(hue), size: 44, iconSize: 22, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: ts(12, 600, c.muted)),
                    const SizedBox(height: 2),
                    Text(name, style: ts(16, 800, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(store.hideAmounts ? '••••' : store.money(balance), style: ts(13, 600, after == null ? c.text : c.muted)),
                  if (after != null && !store.hideAmounts) ...[
                    const SizedBox(height: 2),
                    Text('→ ${store.money(after)}', style: ts(14, 800, after < balance ? c.warn : c.pos)),
                  ],
                ],
              ),
              const SizedBox(width: 6),
              AppIcon(ms('chevron_right'), size: 16, color: c.muted),
            ],
          ),
        ),
      ),
    );

    return KaasiCard(
      padding: EdgeInsets.zero,
      radius: 24,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              children: [
                slot('Move from', from.icon, from.hue, from.name, from.balance, onPickFrom, v == null ? null : from.balance - v - fee),
                Container(height: 1, color: c.border),
                if (toGoal case final g?)
                  slot('Move to goal', ms(g.icon), g.hue, g.name, g.saved, onPickTo, (amount ?? 0) > 0 ? g.saved + amount! : null)
                else
                  slot('Move to', to!.icon, to!.hue, to!.name, to!.balance, onPickTo, v == null ? null : to!.balance + v),
              ],
            ),
            // A 36px button with a 48px tap area.
            Positioned(
              left: 16,
              child: Semantics(
                button: true,
                label: 'Swap from and to',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSwap();
                  },
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c.accentTint,
                          shape: BoxShape.circle,
                          border: Border.all(color: c.surface, width: 3),
                        ),
                        alignment: Alignment.center,
                        child: AnimatedRotation(
                          turns: swaps * 0.5,
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                          child: AppIcon(ms('swap_vert'), size: 18, color: c.link),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.swatch, required this.label, required this.value, required this.onTap});
  final String icon;
  final Swatch swatch;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(icon: icon, swatch: swatch, size: 36, iconSize: 20, radius: 12),
              const SizedBox(height: 10),
              Text(label, style: ts(12, 600, c.muted)),
              const SizedBox(height: 2),
              Text(value, style: ts(16, 800, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChargeRow extends StatelessWidget {
  const _ChargeRow({
    super.key,
    required this.on,
    required this.text,
    required this.typing,
    required this.symbol,
    required this.summary,
    required this.onAdd,
    required this.onEdit,
    required this.onRemove,
  });
  final bool on;
  final String text;
  final bool typing;
  final String symbol;
  final String? summary;
  final VoidCallback onAdd;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (!on) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: onAdd,
          icon: AppIcon(ms('add'), size: 16, color: c.link),
          label: Text('Add a charge', style: ts(14, 700, c.link)),
        ),
      );
    }
    final sw = c.swatch(Hue.orange);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: typing ? c.link : c.border, width: typing ? 1.5 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                children: [
                  IconTile(icon: ms('receipt_long'), swatch: sw, size: 36, iconSize: 20, radius: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Charge', style: ts(15, 700, c.text)),
                        Text('Bank, card or transfer fee', style: ts(12, 500, c.muted)),
                      ],
                    ),
                  ),
                  Text(
                    text.isEmpty ? symbol : '$symbol ${groupDigits(text).replaceAll('+', ' + ').replaceAll('×', ' × ')}',
                    style: ts(17, 800, text.isEmpty ? c.muted : c.text),
                  ),
                  Semantics(
                    button: true,
                    label: 'Remove charge',
                    child: InkResponse(
                      onTap: onRemove,
                      radius: 20,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(child: AppIcon(ms('close'), size: 18, color: c.muted)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (summary != null)
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 6),
            child: Text(summary!, style: ts(12, 600, c.muted)),
          ),
      ],
    );
  }
}

class _BillBanner extends StatelessWidget {
  const _BillBanner({required this.bill});
  final ScannedBill bill;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final r = bill.reading;
    final found = [if (r.merchant != null) r.merchant!, if (r.date != null) DateFormat('d MMM').format(r.date!), if (r.total != null) store.money(r.total!)];
    final missing = [if (r.total == null) 'total', if (r.date == null) 'date'];
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Show the bill',
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  fullscreenDialog: true,
                  builder: (_) => Scaffold(
                    backgroundColor: Colors.black,
                    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Your bill')),
                    body: InteractiveViewer(maxScale: 5, child: Center(child: billImage(bill.imagePath))),
                  ),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: billImage(bill.imagePath, width: 48, height: 64, fit: BoxFit.cover, cacheWidth: 150),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Read from your bill', style: ts(12, 700, c.link)),
                const SizedBox(height: 2),
                Text(
                  found.isEmpty ? 'Nothing could be read. Fill it in below.' : found.join(' · '),
                  style: ts(14, 700, c.text),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(missing.isEmpty ? 'Check it, then save.' : 'No ${missing.join(' or ')} found. Please add it.', style: ts(12, 500, c.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One category in a split and the amount it got.
class _Part {
  _Part(this.id);
  final String id;

  /// What the person typed; null while it follows the total.
  double? typed;
  final ctl = TextEditingController();
}

class _SplitCard extends StatelessWidget {
  const _SplitCard({
    required this.parts,
    required this.amounts,
    required this.left,
    required this.total,
    required this.onTyped,
    required this.onRemove,
    required this.onStop,
    required this.onFocus,
  });
  final List<_Part> parts;
  final List<double> amounts;
  final double left;
  final double? total;
  final void Function(_Part, String) onTyped;
  final void Function(_Part) onRemove;
  final VoidCallback onStop;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final ok = left.abs() < 0.005;
    final status = total == null
        ? 'Enter the amount first.'
        : ok
        ? '${store.money(total!)} of ${store.money(total!)} assigned'
        : left > 0
        ? '${store.money(left)} left to assign'
        : 'Over by ${store.money(-left)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Split between', style: ts(13, 700, c.muted))),
              TextButton(
                onPressed: onStop,
                child: Text('One category', style: ts(13, 700, c.link)),
              ),
            ],
          ),
          for (var i = 0; i < parts.length; i++)
            Builder(
              builder: (context) {
                final cat = store.category(parts[i].id);
                final label = cat == null ? '' : (cat.isSub ? '${store.category(cat.parentId)?.name} › ${cat.name}' : cat.name);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      if (cat != null) IconTile(icon: cat.icon, swatch: c.swatch(cat.hue), size: 32, iconSize: 18, radius: 10),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(label, style: ts(15, 600, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      SizedBox(
                        width: 104,
                        child: TextField(
                          controller: parts[i].ctl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.end,
                          style: ts(15, 700, parts[i].typed == null ? c.muted : c.text),
                          decoration: InputDecoration(isDense: true, prefixText: store.currency.symbol, border: const OutlineInputBorder()),
                          onTap: onFocus,
                          onChanged: (t) => onTyped(parts[i], t),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove ${cat?.name ?? ''}',
                        onPressed: () => onRemove(parts[i]),
                        icon: AppIcon(ms('close'), size: 18, color: c.muted),
                      ),
                    ],
                  ),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6, top: 2),
            child: Text(status, style: ts(13, 700, ok ? c.pos : c.warn)),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6, top: 4),
            child: Text('Tap categories above to add or remove them. Amounts you leave alone share what is left.', style: ts(12, 500, c.muted)),
          ),
        ],
      ),
    );
  }
}
