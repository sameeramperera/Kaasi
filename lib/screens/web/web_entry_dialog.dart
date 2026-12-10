import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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
  late DateTime _date = widget.editing?.date ?? DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _titleFocus.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _value => parseAmount(_amount.text.replaceAll(RegExp(r'[+*x×.]\s*$'), ''));
  bool get _transfer => _kind == EntryKind.transfer;
  bool get _valid => (_value ?? 0) > 0 && (_transfer ? _from != _to : _cat != null);

  int _swaps = 0;

  void _swap() => setState(() {
    final from = _from;
    _from = _to;
    _to = from;
    _swaps++;
  });

  void _pick({String? from, String? to}) {
    if (_transfer && ((from != null && from == _to) || (to != null && to == _from))) return _swap();
    setState(() {
      if (from != null) _from = from;
      if (to != null) _to = to;
    });
  }

  void _setKind(EntryKind k) => setState(() {
    // Expense and income categories are different lists.
    if ((k == EntryKind.income) != (_kind == EntryKind.income)) _cat = null;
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
    final changes = _store.balanceChanges(kind: _kind, amount: _value!, accountId: _from, toAccountId: _transfer ? _to : null, replacing: e);
    if (!await confirmOverdraw(context, _store, changes) || !mounted) return;
    List<String>? ids;
    if (e == null) {
      ids = _store.addEntry(
        kind: _kind,
        amount: _value!,
        accountId: _from,
        toAccountId: _transfer ? _to : null,
        categoryId: _transfer ? null : _cat,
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
        toAccountId: _transfer ? _to : null,
        categoryId: _transfer ? null : _cat,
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
                    items: accounts,
                    value: _to,
                    width: double.infinity,
                    onChanged: (x) => _pick(to: x),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_transfer && _from == _to)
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
                          final cats = _CategoryPicker(income: income, value: _cat, onChanged: (id) => setState(() => _cat = id));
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
  const _CategoryPicker({required this.income, required this.value, required this.onChanged});
  final bool income;
  final String? value;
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
        WebGrid(minWidth: 92, gap: 8, max: 4, children: [for (final cat in store.categoriesFor(income: income)) tile(cat, cat.id == main?.id)]),
        if (subs.isNotEmpty) ...[
          const SizedBox(height: 14),
          WebLabel('${main!.name}: more exact (optional)'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final s in subs) tile(s, s.id == value, small: true)]),
        ],
      ],
    );
  }
}
