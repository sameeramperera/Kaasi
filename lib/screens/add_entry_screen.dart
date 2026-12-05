import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:kasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kasi_store.dart';
import '../data/models.dart';
import '../theme/kasi_theme.dart';
import '../widgets/amount_keypad.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import '../widgets/layout.dart';
import '../data/bill_parser.dart';
import '../platform/platform.dart';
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
  // Set in initState.
  late String _from;
  late String _to;
  int _swaps = 0;
  bool _showSumTip = false;
  DateTime _date = DateTime.now();

  List<Category> get _cats => context.read<KasiStore>().categoriesFor(income: _kind == EntryKind.income);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _categoryId = _cats.first.id;
    final store = context.read<KasiStore>();
    _from = store.defaultAccountId();
    _to = store.defaultAccountId(1);
    // Shown once, the first time.
    _showSumTip = !store.seenSumTip;
    store.markSumTipSeen();
    final bill = widget.bill;
    if (bill != null) {
      final t = bill.reading.total;
      if (t != null) _amount = t == t.roundToDouble() ? t.toStringAsFixed(0) : t.toStringAsFixed(2);
      _keypad = t == null;
      final d = bill.reading.date;
      if (d != null) _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute);
      _categoryId = store.suggestCategoryForBill(bill.reading.merchant, bill.lines) ?? _categoryId;
      _party.text = bill.reading.merchant ?? '';
    }
    final e = widget.editing;
    if (e != null) {
      final a = e.amount;
      _amount = a == a.roundToDouble() ? a.toStringAsFixed(0) : a.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');
      _keypad = false;
      _categoryId = e.categoryId ?? _categoryId;
      _from = e.accountId;
      _to = e.toAccountId ?? (e.accountId == _to ? _from : _to);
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
    super.dispose();
  }

  void _setKind(EntryKind k) => setState(() {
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
    if (_kind == EntryKind.transfer) return _from != _to;
    return _categoryId != null;
  }

  void _save() {
    final store = context.read<KasiStore>();
    final v = _value!;
    final e = widget.editing;
    if (e != null) {
      // Keep the entry's time of day; only the day may change.
      store.updateEntry(
        e.id,
        kind: _kind,
        amount: v,
        accountId: _from,
        toAccountId: _kind == EntryKind.transfer ? _to : null,
        categoryId: _kind == EntryKind.transfer ? null : _categoryId,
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
    store.addEntry(
      kind: _kind,
      amount: v,
      accountId: _from,
      toAccountId: _kind == EntryKind.transfer ? _to : null,
      categoryId: _kind == EntryKind.transfer ? null : _categoryId,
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
    showToast(context, f > 0 ? '$what of ${store.money(v)} saved, with a ${store.money(f)} charge.' : '$what of ${store.money(v)} saved.');
  }

  Future<void> _confirmDelete() async {
    _closeInputs();
    final store = context.read<KasiStore>();
    final e = widget.editing!;
    final sure = await showKasiSheet<bool>(context, (ctx) {
      final c = ctx.c;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Delete this entry?', style: ts(19, 800, c.text)),
          const SizedBox(height: 8),
          Text("${e.title} · ${store.money(e.amount)}. Balances go back to how they were before it. This can't be undone.", style: ts(14, 500, c.muted, height: 1.4)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: PillButton(label: 'Keep it', primary: false, onTap: () => Navigator.of(ctx).pop(false)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Material(
                  color: c.warn,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => Navigator.of(ctx).pop(true),
                    child: SizedBox(
                      height: 54,
                      child: Center(child: Text('Delete', style: ts(15, 700, Colors.white))),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    });
    if (sure != true || !mounted) return;
    store.deleteEntry(e.id);
    Navigator.of(context).pop();
    showToast(context, 'Entry deleted.');
  }

  Future<void> _pickAccount(bool from) async {
    _closeInputs();
    final store = context.read<KasiStore>();
    final current = from ? _from : _to;
    final picked = await showKasiSheet<String>(context, (ctx) {
      final c = ctx.c;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(from ? (_kind == EntryKind.income ? 'Received into' : (_kind == EntryKind.transfer ? 'Move from' : 'Paid from')) : 'Move to', style: ts(19, 800, c.text)),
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
        ],
      );
    });
    if (picked == null) return;
    setState(() {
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
    _swaps++;
    final f = _from;
    _from = _to;
    _to = f;
  }

  Future<void> _pickDate() async {
    _closeInputs();
    final d = await showKasiDatePicker(context, initial: _date, last: DateTime.now());
    if (d != null) setState(() => _date = d);
  }

  String? _chargeSummary(KasiStore store) {
    final v = _value, f = _feeValue;
    if (v == null || v <= 0 || f <= 0) return null;
    return switch (_kind) {
      EntryKind.income => f >= v ? 'The charge is more than the income.' : 'You keep ${store.money(v - f)} after the charge.',
      EntryKind.transfer => '${store.account(_from).name} pays ${store.money(v + f)} in total.',
      _ => 'You pay ${store.money(v + f)} in total.',
    };
  }

  String get _dateLabel {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(_date.year, _date.month, _date.day);
    if (day == today) return 'Today, ${DateFormat('d MMM').format(_date)}';
    if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, ${DateFormat('d MMM').format(_date)}';
    return DateFormat(_date.year == now.year ? 'EEE, d MMM' : 'd MMM yyyy').format(_date);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KasiStore>();
    final tr = _kind == EntryKind.transfer;
    final saveLabel = widget.editing != null
        ? 'Save changes'
        : switch (_kind) {
            EntryKind.income => 'Save income',
            EntryKind.transfer => 'Save transfer',
            _ => 'Save expense',
          };
    final fromLabel = _kind == EntryKind.income ? 'Received into' : 'Paid from';
    final noteOpen = _noteFocus.hasFocus || _note.text.isNotEmpty;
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    RoundIconButton(icon: ms('close'), label: 'Close', onTap: () => Navigator.of(context).pop()),
                    Expanded(
                      child: Center(child: Text(widget.editing == null ? 'New entry' : 'Edit entry', style: ts(17, 700, c.text))),
                    ),
                    if (widget.editing == null)
                      const SizedBox(width: 44)
                    else
                      RoundIconButton(icon: ms('delete'), label: 'Delete entry', foreground: c.warn, onTap: _confirmDelete),
                  ],
                ),
              ),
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
                    if ((_amount.contains(RegExp('[+×]')) && _value != null) || _showSumTip)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            _amount.contains(RegExp('[+×]')) && _value != null
                                ? '= ${store.money(_value!)}'
                                : isDesktop(context)
                                ? 'Type the amount · + and * add up · Enter saves'
                                : 'Use + and × to add up, e.g. 1000+250',
                            style: ts(12, 500, c.muted),
                          ),
                        ),
                      ),
                    if (tr) ...[
                      const SizedBox(height: 18),
                      _TransferCard(
                        from: store.account(_from),
                        to: store.account(_to),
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
                      Row(
                        children: [
                          Expanded(child: Text('Category', style: ts(15, 700, c.text))),
                          TextButton.icon(
                            onPressed: () async {
                              _closeInputs();
                              final cat = await showNewCategorySheet(context, income: _kind == EntryKind.income);
                              if (cat != null && mounted) setState(() => _categoryId = cat.id);
                            },
                            icon: AppIcon(ms('add'), size: 16, color: c.link),
                            label: Text('New category', style: ts(14, 700, c.link)),
                          ),
                        ],
                      ),
                      _CategoryPages(
                        categories: _cats,
                        selected: store.mainCategory(_categoryId)?.id,
                        onPick: (id) {
                          _closeInputs();
                          setState(() => _categoryId = id);
                        },
                      ),
                      if (store.mainCategory(_categoryId) != null)
                        _SubcategoryRow(
                          main: store.mainCategory(_categoryId)!,
                          selected: _categoryId,
                          onPick: (id) {
                            _closeInputs();
                            setState(() => _categoryId = id);
                          },
                          onAdd: () async {
                            _closeInputs();
                            final main = store.mainCategory(_categoryId)!;
                            final sub = await showNewCategorySheet(context, income: _kind == EntryKind.income, parent: main);
                            if (sub != null && mounted) setState(() => _categoryId = sub.id);
                          },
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
                    GestureDetector(
                      key: _noteKey,
                      onTap: () => _noteFocus.requestFocus(),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        padding: EdgeInsets.fromLTRB(16, noteOpen ? 14 : 0, 16, noteOpen ? 10 : 0),
                        constraints: BoxConstraints(minHeight: noteOpen ? 120 : 52),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(noteOpen ? 22 : 26),
                          border: Border.all(color: _noteFocus.hasFocus ? c.link : c.border, width: _noteFocus.hasFocus ? 1.5 : 1),
                          boxShadow: c.shadow,
                        ),
                        child: Row(
                          crossAxisAlignment: noteOpen ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                          children: [
                            Padding(
                              padding: EdgeInsets.only(top: noteOpen ? 2 : 0),
                              child: AppIcon(ms('edit_note'), size: 20, color: _noteFocus.hasFocus ? c.link : c.muted),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _note,
                                focusNode: _noteFocus,
                                minLines: noteOpen ? 3 : 1,
                                maxLines: noteOpen ? 6 : 1,
                                maxLength: 300,
                                textCapitalization: TextCapitalization.sentences,
                                onChanged: (_) => setState(() {}),
                                style: ts(15, 500, c.text, height: 1.4),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  counterText: '',
                                  contentPadding: EdgeInsets.zero,
                                  hintText: noteOpen ? 'What was it for? Who with?' : 'Add a note',
                                  hintStyle: ts(15, 500, c.muted, height: 1.4),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Desktop: the keyboard types the amount (Enter saves).
              if (isDesktop(context)) ...[
                AmountKeypad(
                  showPad: false,
                  onKey: (k) => setState(() => _typingFee ? _fee = applyAmountKey(_fee, k) : _amount = applyAmountKey(_amount, k)),
                  onClear: () => setState(() => _typingFee ? _fee = '' : _amount = ''),
                  onDone: () => _typingFee ? _closeInputs() : (_valid ? _save() : null),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: PillButton(label: saveLabel, height: 58, onTap: _valid ? _save : null),
                  ),
                ),
              ] else if (_keypad)
                AmountKeypad(
                  onKey: (k) => setState(() => _typingFee ? _fee = applyAmountKey(_fee, k) : _amount = applyAmountKey(_amount, k)),
                  onClear: () => setState(() => _typingFee ? _fee = '' : _amount = ''),
                  onDone: _closeInputs,
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: PillButton(label: saveLabel, height: 58, onTap: _valid ? _save : null),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
    final store = context.watch<KasiStore>();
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
                      opacity: _blink.drive(TweenSequence([TweenSequenceItem(tween: ConstantTween(1.0), weight: 1), TweenSequenceItem(tween: ConstantTween(0.0), weight: 1)])),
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
    required this.amount,
    required this.fee,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
    required this.swaps,
  });
  final Account from;
  final Account to;
  final double? amount;
  final double fee;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onSwap;
  final int swaps;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KasiStore>();
    final v = (amount ?? 0) > 0 && from.id != to.id ? amount! : null;

    Widget slot(String label, Account a, VoidCallback onTap, double? after) => Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
          child: Row(
            children: [
              IconTile(icon: a.icon, swatch: c.swatch(a.hue), size: 44, iconSize: 22, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: ts(12, 600, c.muted)),
                    const SizedBox(height: 2),
                    Text(a.name, style: ts(16, 800, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(store.hideAmounts ? '••••' : store.money(a.balance, cents: false), style: ts(13, 600, after == null ? c.text : c.muted)),
                  if (after != null && !store.hideAmounts) ...[
                    const SizedBox(height: 2),
                    Text('→ ${store.money(after, cents: false)}', style: ts(14, 800, after < a.balance ? c.warn : c.pos)),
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

    return KasiCard(
      padding: EdgeInsets.zero,
      radius: 24,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              children: [
                slot('Move from', from, onPickFrom, v == null ? null : from.balance - v - fee),
                Container(height: 1, color: c.border),
                slot('Move to', to, onPickTo, v == null ? null : to.balance + v),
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

class _CategoryPages extends StatefulWidget {
  const _CategoryPages({required this.categories, required this.selected, required this.onPick});
  final List<Category> categories;
  final String? selected;
  final ValueChanged<String> onPick;

  @override
  State<_CategoryPages> createState() => _CategoryPagesState();
}

class _CategoryPagesState extends State<_CategoryPages> {
  static const perPage = 8;
  final _pager = PageController();
  int _page = 0;

  @override
  void didUpdateWidget(_CategoryPages old) {
    super.didUpdateWidget(old);
    // A new category may be on another page: show that page.
    final i = widget.categories.indexWhere((c) => c.id == widget.selected);
    if (widget.selected != old.selected && i >= 0 && i ~/ perPage != _page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pager.hasClients) _pager.animateToPage(i ~/ perPage, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final pages = (widget.categories.length / perPage).ceil();
    return Column(
      children: [
        // Height follows the screen width so narrow phones do not overflow.
        LayoutBuilder(
          builder: (context, box) {
            final tileW = (box.maxWidth - 3 * 8) / 4;
            final tileH = math.max(tileW / 0.9, 82.0);
            return SizedBox(
              height: tileH * 2 + 8 + 8,
              child: PageView.builder(
                controller: _pager,
                physics: const _QuickPagePhysics(),
                itemCount: pages,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, p) {
                  final slice = widget.categories.skip(p * perPage).take(perPage).toList();
                  return GridView.count(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: tileW / tileH,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    physics: const NeverScrollableScrollPhysics(),
                    children: [for (final cat in slice) _CategoryTile(category: cat, selected: cat.id == widget.selected, onTap: () => widget.onPick(cat.id))],
                  );
                },
              ),
            );
          },
        ),
        if (pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < pages; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(color: i == _page ? c.link : c.track, borderRadius: BorderRadius.circular(3)),
                ),
            ],
          ),
      ],
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.selected, required this.onTap});
  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.accentTint : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: selected ? c.link : c.border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTile(icon: category.icon, swatch: c.swatch(category.hue), size: 34, iconSize: 18, radius: 12),
                const SizedBox(height: 5),
                Text(
                  category.name,
                  textAlign: TextAlign.center,
                  style: ts(12, selected ? 800 : 600, selected ? c.link : c.text, height: 1.15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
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
                  Text(text.isEmpty ? symbol : '$symbol ${groupDigits(text).replaceAll('+', ' + ').replaceAll('×', ' × ')}', style: ts(17, 800, text.isEmpty ? c.muted : c.text)),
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

class _SubcategoryRow extends StatelessWidget {
  const _SubcategoryRow({required this.main, required this.selected, required this.onPick, required this.onAdd});
  final Category main;
  final String? selected;
  final ValueChanged<String> onPick;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final subs = context.watch<KasiStore>().subcategoriesOf(main.id);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          ChoiceChipPill(label: subs.isEmpty ? main.name : 'Just ${main.name}', selected: selected == main.id, onTap: () => onPick(main.id)),
          for (final s in subs) ChoiceChipPill(label: s.name, selected: selected == s.id, onTap: () => onPick(s.id)),
          Material(
            color: Colors.transparent,
            shape: StadiumBorder(side: BorderSide(color: c.link.withValues(alpha: 0.5), width: 1.2)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onAdd,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(ms('add'), size: 15, color: c.link),
                    const SizedBox(width: 4),
                    Text('Sub-category', style: ts(13, 700, c.link)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short flick changes page; Flutter's default needs a long drag.
class _QuickPagePhysics extends PageScrollPhysics {
  const _QuickPagePhysics({super.parent});

  @override
  _QuickPagePhysics applyTo(ScrollPhysics? ancestor) => _QuickPagePhysics(parent: buildParent(ancestor));

  @override
  double get minFlingVelocity => 30; // Flutter default: 50 px/s

  @override
  double get minFlingDistance => 6; // Flutter default: 18 px

  @override
  double? get dragStartDistanceMotionThreshold => 2;

  @override
  SpringDescription get spring => const SpringDescription(mass: 0.5, stiffness: 160, damping: 18);
}

class _BillBanner extends StatelessWidget {
  const _BillBanner({required this.bill});
  final ScannedBill bill;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KasiStore>();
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
                Text(found.isEmpty ? 'Nothing could be read. Fill it in below.' : found.join(' · '), style: ts(14, 700, c.text), maxLines: 2, overflow: TextOverflow.ellipsis),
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
