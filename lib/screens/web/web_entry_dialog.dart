import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/category_split.dart';
import '../../data/kaasi_store.dart';
import '../../data/models.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import '../../widgets/date_sheet.dart';
import '../new_category_sheet.dart';
import 'web_kit.dart';

Future<void> showWebEntryDialog(BuildContext context, {EntryKind kind = EntryKind.expense, Entry? editing}) => showDialog<void>(
  context: context,
  barrierColor: context.c.scrim,
  builder: (_) => _EntryDialog(kind: editing?.kind ?? kind, editing: editing),
);

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({required this.kind, this.editing});
  final EntryKind kind;
  final Entry? editing;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  late final KaasiStore _store = context.read<KaasiStore>();
  late EntryKind _kind = widget.kind;
  late final _amount = TextEditingController(text: widget.editing == null ? '' : groupDigits(plainAmount(widget.editing!.amount)));
  // A title that is only the category's name was never typed, so it isn't shown.
  late final _title = TextEditingController(
    text: widget.editing == null || widget.editing!.title == _store.category(widget.editing!.categoryId)?.name ? '' : widget.editing!.title,
  );
  final _titleFocus = FocusNode();
  late final _note = TextEditingController(text: widget.editing?.note ?? '');
  late String _from = widget.editing?.accountId ?? _store.defaultAccountId();
  late String _to = widget.editing?.toAccountId ?? _store.defaultAccountId(1);
  late String? _cat = widget.editing?.categoryId;

  /// A transfer into a goal rather than an account.
  late String? _toGoal = widget.editing?.toGoalId;

  /// Split between categories: each part has a category and a typed amount, or shares what is left.
  late bool _split = widget.editing?.isSplit ?? false;
  late final List<_WebPart> _parts = [for (final p in widget.editing?.splits ?? const <CategoryShare>[]) _WebPart(p.categoryId)..typed = p.amount];
  late DateTime _date = widget.editing?.date ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _syncParts();
  }

  int get _decimals => _store.currency.decimals;

  List<double> get _partAmounts => fillShares(_value ?? 0, [for (final p in _parts) p.typed], decimals: _decimals);

  /// What the parts still need to add up to the total; negative when they go over.
  double get _left => (_value ?? 0) - _partAmounts.fold<double>(0, (t, a) => t + a);

  List<CategoryShare> get _shares {
    if (!_split) return const [];
    final a = _partAmounts;
    return [for (var i = 0; i < _parts.length; i++) CategoryShare(_parts[i].id, a[i])];
  }

  void _syncParts({_WebPart? editing}) {
    final a = _partAmounts;
    for (var i = 0; i < _parts.length; i++) {
      if (_parts[i] != editing) _parts[i].ctl.text = plainAmount(a[i], decimals: _decimals);
    }
  }

  void _startSplit() {
    if (_cat == null) return;
    setState(() {
      _split = true;
      _parts
        ..clear()
        ..add(_WebPart(_cat!));
      _syncParts();
    });
  }

  void _stopSplit() {
    if (_parts.isNotEmpty) {
      final a = _partAmounts;
      var best = 0;
      for (var i = 1; i < a.length; i++) {
        if (a[i] > a[best]) best = i;
      }
      _cat = _parts[best].id;
    }
    for (final p in _parts) {
      p.ctl.dispose();
    }
    _parts.clear();
    _split = false;
  }

  /// A tap on a category: picks it, or in a split adds it, or takes it out again.
  void _tapCategory(String? id) {
    if (id == null) return;
    setState(() {
      _cat = id;
      if (!_split) return;
      final had = _parts.where((p) => p.id == id).firstOrNull;
      if (had == null) {
        _parts.add(_WebPart(id));
      } else {
        _parts.remove(had);
        had.ctl.dispose();
        if (_parts.isEmpty) _split = false;
      }
      _syncParts();
    });
  }

  @override
  void dispose() {
    for (final p in _parts) {
      p.ctl.dispose();
    }
    _amount.dispose();
    _title.dispose();
    _titleFocus.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _value => parseAmount(_amount.text.replaceAll(RegExp(r'[+*x×.]\s*$'), ''));
  bool get _transfer => _kind == EntryKind.transfer;
  bool get _valid {
    if ((_value ?? 0) <= 0) return false;
    if (_transfer) return _toGoal != null || _from != _to;
    if (_split) return _parts.isNotEmpty && _partAmounts.every((a) => a > 0) && _left.abs() < 0.005;
    return _cat != null;
  }

  int _swaps = 0;

  void _swap() => setState(() {
    // A goal can only be the destination.
    if (_toGoal != null) return;
    final from = _from;
    _from = _to;
    _to = from;
    _swaps++;
  });

  void _pick({String? from, String? to}) {
    if (to != null && to.startsWith('goal:')) return setState(() => _toGoal = to.substring(5));
    if (to != null) _toGoal = null;
    if (_transfer && ((from != null && from == _to) || (to != null && to == _from))) return _swap();
    setState(() {
      if (from != null) _from = from;
      if (to != null) _to = to;
    });
  }

  void _setKind(EntryKind k) => setState(() {
    // Expense and income categories are different lists.
    if ((k == EntryKind.income) != (_kind == EntryKind.income)) {
      if (_split) _stopSplit();
      _cat = null;
    }
    _kind = k;
  });

  Future<void> _pickDate() async {
    final d = await showKaasiDatePicker(context, initial: _date, last: DateTime.now().add(const Duration(days: 365)));
    if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, _date.hour, _date.minute));
  }

  Future<void> _save() async {
    if (!_valid) return;
    final title = _title.text.trim();
    final e = widget.editing;
    final changes = _store.balanceChanges(kind: _kind, amount: _value!, accountId: _from, toAccountId: _transfer && _toGoal == null ? _to : null, replacing: e);
    if (!await confirmOverdraw(context, _store, changes) || !mounted) return;
    List<String>? ids;
    if (e == null) {
      ids = _store.addEntry(
        kind: _kind,
        amount: _value!,
        accountId: _from,
        toAccountId: _transfer && _toGoal == null ? _to : null,
        toGoalId: _transfer ? _toGoal : null,
        categoryId: _transfer ? null : (_split ? _parts.first.id : _cat),
        splits: _shares,
        title: title,
        note: _note.text.trim(),
        date: _date,
      );
    } else {
      _store.updateEntry(
        e.id,
        kind: _kind,
        amount: _value!,
        accountId: _from,
        toAccountId: _transfer && _toGoal == null ? _to : null,
        toGoalId: _transfer ? _toGoal : null,
        categoryId: _transfer ? null : (_split ? _parts.first.id : _cat),
        splits: _shares,
        note: _note.text.trim(),
        date: _date,
        title: title,
      );
    }
    Navigator.of(context).pop();
    final store = _store;
    showToast(context, e == null ? 'Saved.' : 'Changes saved.', onUndo: ids == null ? null : () => store.undoAdd(ids!));
  }

  Future<void> _delete() async {
    final ok = await confirmAction(context, title: 'Delete this entry?', message: 'Its amount comes back off the account balance.', action: 'Delete');
    if (!ok || !mounted) return;
    _store.deleteEntry(widget.editing!.id);
    Navigator.of(context).pop();
    showToast(context, 'Deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final accounts = {
      for (final a in store.moneyAccounts) a.id: a.name,
      for (final id in [_from, _to])
        if (store.accounts.any((a) => a.id == id && !store.moneyAccounts.contains(a))) id: store.account(id).name,
    };
    final v = _value;
    final summing = RegExp(r'[+*x×]').hasMatch(_amount.text);
    final kindName = switch (_kind) {
      EntryKind.income => 'income',
      EntryKind.transfer => 'transfer',
      _ => 'expense',
    };
    final income = _kind == EntryKind.income;

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_transfer) ...[_PartyField(controller: _title, focus: _titleFocus, income: income), const SizedBox(height: 14)],
        _Field(
          'Amount',
          TextField(
            controller: _amount,
            autofocus: widget.editing == null,
            inputFormatters: [AmountInputFormatter()],
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _save(),
            style: ts(26, 800, c.text, spacing: -0.5),
            decoration: webInput(
              context,
              prefix: store.currency.symbol,
              prefixSize: 18,
            ).copyWith(fillColor: c.surface2, hintStyle: ts(26, 800, c.muted.withValues(alpha: 0.5)), contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16)),
          ),
        ),
        const SizedBox(height: 6),
        Text(summing && v != null ? '= ${store.money(v)}' : 'Type 1000+250 to add up · Enter saves', style: ts(12, summing ? 700 : 500, summing ? c.link : c.muted)),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: _Field(
                _transfer ? 'From' : (income ? 'Received into' : 'Paid from'),
                WebSelect<String>(
                  items: accounts,
                  value: _from,
                  width: double.infinity,
                  onChanged: (x) => _pick(from: x),
                ),
              ),
            ),
            if (_transfer) ...[
              _SwapButton(turns: _swaps / 2, onTap: _swap),
              Expanded(
                child: _Field(
                  'To',
                  WebSelect<String>(
                    items: {...accounts, for (final g in store.goals) 'goal:${g.id}': 'Goal · ${g.name}'},
                    value: _toGoal != null && store.goals.any((g) => g.id == _toGoal) ? 'goal:$_toGoal' : _to,
                    width: double.infinity,
                    onChanged: (x) => _pick(to: x),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_transfer && _toGoal == null && _from == _to)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Pick two different accounts.', style: ts(12, 600, c.warn)),
          ),
        const SizedBox(height: 14),
        _Field('Date', _DateField(date: _date, onTap: _pickDate)),
        if (_transfer) ...[
          const SizedBox(height: 14),
          _Field(
            'Description',
            TextField(
              controller: _title,
              style: ts(14, 600, c.text),
              decoration: webInput(context, hint: 'Transfer'),
            ),
          ),
        ],
        const SizedBox(height: 14),
        _Field(
          'Note',
          TextField(
            controller: _note,
            style: ts(14, 500, c.text),
            decoration: webInput(context, hint: 'Optional'),
          ),
        ),
      ],
    );

    return Dialog(
      backgroundColor: c.surface,
      insetPadding: const EdgeInsets.all(32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _transfer ? 560 : 900),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DialogHeader(title: widget.editing == null ? 'New entry' : 'Edit entry', kind: _kind, onKind: _setKind),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: _transfer
                    ? form
                    : LayoutBuilder(
                        builder: (_, box) {
                          final cats = Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _CategoryPicker(income: income, value: _cat, marked: _split ? {for (final p in _parts) p.id} : null, onChanged: _tapCategory),
                              const SizedBox(height: 12),
                              if (_split)
                                _SplitSection(
                                  parts: _parts,
                                  amounts: _partAmounts,
                                  left: _left,
                                  total: _value,
                                  onTyped: (p, t) => setState(() {
                                    p.typed = t.trim().isEmpty ? null : parseAmount(t);
                                    _syncParts(editing: p);
                                  }),
                                  onRemove: (p) => _tapCategory(p.id),
                                  onStop: () => setState(_stopSplit),
                                )
                              else if (_cat != null)
                                Align(alignment: Alignment.centerLeft, child: WebLink('Split between categories', onTap: _startSplit)),
                            ],
                          );
                          if (box.maxWidth < 680) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [form, const SizedBox(height: 20), cats]);
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: form),
                              const SizedBox(width: 24),
                              Expanded(child: cats),
                            ],
                          );
                        },
                      ),
              ),
            ),
            _DialogFooter(saveLabel: widget.editing == null ? 'Save $kindName' : 'Save changes', onSave: _valid ? _save : null, onDelete: widget.editing == null ? null : _delete),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [WebLabel(label), const SizedBox(height: 6), child]);
}

/// "Paid to" / "Received from", with names used before while it has focus.
class _PartyField extends StatefulWidget {
  const _PartyField({required this.controller, required this.focus, required this.income});
  final TextEditingController controller;
  final FocusNode focus;
  final bool income;

  @override
  State<_PartyField> createState() => _PartyFieldState();
}

class _PartyFieldState extends State<_PartyField> {
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final hints = widget.focus.hasFocus ? store.partySuggestions(widget.controller.text, income: widget.income) : const <String>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Field(
          widget.income ? 'Received from' : 'Paid to',
          Focus(
            onFocusChange: (_) => setState(() {}),
            child: TextField(
              controller: widget.controller,
              focusNode: widget.focus,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => FocusScope.of(context).nextFocus(),
              style: ts(14, 600, c.text),
              decoration: webInput(context, hint: widget.income ? 'Person or company' : 'Shop or person').copyWith(counterText: ''),
            ),
          ),
        ),
        if (hints.isNotEmpty)
          // Inside the field's tap region, so a click doesn't close it first.
          TextFieldTapRegion(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final h in hints)
                    ChoiceChipPill(
                      label: h,
                      selected: false,
                      onTap: () => setState(() {
                        widget.controller.value = TextEditingValue(
                          text: h,
                          selection: TextSelection.collapsed(offset: h.length),
                        );
                        FocusScope.of(context).nextFocus();
                      }),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SwapButton extends StatelessWidget {
  const _SwapButton({required this.turns, required this.onTap});
  final double turns;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        height: 44,
        child: Center(
          child: Tooltip(
            message: 'Swap From and To',
            child: Material(
              color: c.surface2,
              shape: CircleBorder(side: BorderSide(color: c.border)),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox(
                  width: 34,
                  height: 34,
                  child: Center(
                    child: AnimatedRotation(
                      turns: turns,
                      duration: const Duration(milliseconds: 250),
                      child: AppIcon(ms('swap_horiz'), size: 18, color: c.link),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onTap});
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            AppIcon(ms('calendar_today'), size: 16, color: c.muted),
            const SizedBox(width: 10),
            Expanded(child: Text('${DateFormat('EEE, d MMM yyyy').format(date)} · ${store.time(date)}', style: ts(14, 600, c.text))),
          ],
        ),
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  const _DialogHeader({required this.title, required this.kind, required this.onKind});
  final String title;
  final EntryKind kind;
  final ValueChanged<EntryKind> onKind;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 18, 18, 18),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(title, style: ts(18, 800, c.text))),
          WebTabs<EntryKind>(options: const {EntryKind.expense: 'Expense', EntryKind.income: 'Income', EntryKind.transfer: 'Transfer'}, value: kind, onChanged: onKind),
          const SizedBox(width: 12),
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            style: IconButton.styleFrom(side: BorderSide(color: c.border)),
            icon: AppIcon(ms('close'), size: 18, color: c.text),
          ),
        ],
      ),
    );
  }
}

class _DialogFooter extends StatelessWidget {
  const _DialogFooter({required this.saveLabel, required this.onSave, required this.onDelete});
  final String saveLabel;
  final VoidCallback? onSave;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.c.border)),
    ),
    child: Row(
      children: [
        if (onDelete != null) WebButton(label: 'Delete', icon: 'delete', danger: true, onTap: onDelete),
        const Spacer(),
        WebButton(label: 'Cancel', onTap: () => Navigator.of(context).pop()),
        const SizedBox(width: 10),
        WebButton(label: saveLabel, primary: true, onTap: onSave),
      ],
    ),
  );
}

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({required this.income, required this.value, required this.onChanged, this.marked});
  final bool income;
  final String? value;

  /// Several lit at once, for a split.
  final Set<String>? marked;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final picked = store.category(value);
    final main = picked == null ? null : (picked.isSub ? store.category(picked.parentId) : picked);
    final subs = main == null ? <Category>[] : store.subcategoriesOf(main.id);
    Widget tile(Category cat, bool on, {bool small = false}) => Material(
      color: on ? c.accentTint : c.surface2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: on ? c.link : Colors.transparent, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onChanged(cat.id),
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: small ? 8 : 12, horizontal: 6),
          child: small
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(cat.icon, size: 16, color: c.swatch(cat.hue).fg),
                    const SizedBox(width: 6),
                    Text(cat.name, style: ts(13, 700, c.text)),
                  ],
                )
              : Column(
                  children: [
                    AppIcon(cat.icon, size: 22, color: c.swatch(cat.hue).fg),
                    const SizedBox(height: 6),
                    Text(cat.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 700, c.text)),
                  ],
                ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Category', style: ts(15, 700, c.text))),
            WebLink(
              '+ New category',
              onTap: () async {
                final made = await showNewCategorySheet(context, income: income);
                if (made != null) onChanged(made.id);
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        WebGrid(minWidth: 92, gap: 8, max: 4, children: [for (final cat in store.categoriesFor(income: income)) tile(cat, marked != null ? (marked!.contains(cat.id) || marked!.any((id) => store.category(id)?.parentId == cat.id)) : cat.id == main?.id)]),
        if (subs.isNotEmpty) ...[
          const SizedBox(height: 14),
          WebLabel('${main!.name}: more exact (optional)'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final s in subs) tile(s, marked?.contains(s.id) ?? s.id == value, small: true)]),
        ],
      ],
    );
  }
}

/// One category in a split and the amount it got.
class _WebPart {
  _WebPart(this.id);
  final String id;

  /// What the person typed; null while it follows the total.
  double? typed;
  final ctl = TextEditingController();
}

class _SplitSection extends StatelessWidget {
  const _SplitSection({required this.parts, required this.amounts, required this.left, required this.total, required this.onTyped, required this.onRemove, required this.onStop});
  final List<_WebPart> parts;
  final List<double> amounts;
  final double left;
  final double? total;
  final void Function(_WebPart, String) onTyped;
  final void Function(_WebPart) onRemove;
  final VoidCallback onStop;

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
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: WebLabel('SPLIT BETWEEN')),
              WebLink('One category', onTap: onStop),
            ],
          ),
          const SizedBox(height: 8),
          for (final p in parts)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(() {
                      final cat = store.category(p.id);
                      if (cat == null) return '';
                      final parent = cat.parentId == null ? null : store.category(cat.parentId);
                      return parent == null ? cat.name : '${parent.name} › ${cat.name}';
                    }(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 600, c.text)),
                  ),
                  SizedBox(
                    width: 130,
                    child: TextField(
                      controller: p.ctl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      textAlign: TextAlign.end,
                      onChanged: (t) => onTyped(p, t),
                      style: ts(14, 700, p.typed == null ? c.muted : c.text),
                      decoration: webInput(context, prefix: store.currency.symbol),
                    ),
                  ),
                  IconButton(tooltip: 'Remove', onPressed: () => onRemove(p), icon: AppIcon(ms('close'), size: 18, color: c.muted)),
                ],
              ),
            ),
          Text(status, style: ts(12, 700, ok ? c.pos : c.warn)),
          const SizedBox(height: 2),
          Text('Click categories above to add or remove them. Amounts you leave alone share what is left.', style: ts(12, 500, c.muted)),
        ],
      ),
    );
  }
}
