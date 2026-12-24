import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/goal.dart';
import '../data/kaasi_store.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import '../widgets/layout.dart';
import '../widgets/own_icon_sheet.dart';
import 'accounts_screen.dart' show BigAmountField;

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String _amt(KaasiStore store, double v) => store.hideAmounts ? '••••' : store.money(v);

/// What you are saving up for, and how far along each goal is.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(child: Text('Goals', style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(icon: ms('add'), label: 'Add goal', onTap: () => showGoalEditor(context)),
              ],
            ),
            const SizedBox(height: 16),
            const GoalsBody(),
          ],
        ),
      ),
    );
  }
}

/// The summary and the list of goals. Shared by the phone and the web page.
class GoalsBody extends StatelessWidget {
  const GoalsBody({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final views = [for (final g in store.goals) store.goalView(g)];
    final active = views.where((g) => !g.isDone).toList();
    final done = views.where((g) => g.isDone).toList();
    final totalTarget = active.fold<double>(0, (t, g) => t + g.target);
    final totalSaved = active.fold<double>(0, (t, g) => t + g.saved);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (store.goals.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            child: Column(
              children: [
                IconTile(icon: ms('flag'), swatch: c.swatch(Hue.green), size: 56, iconSize: 26, circle: true),
                const SizedBox(height: 14),
                Text('No goals yet', style: ts(16, 700, c.text)),
                const SizedBox(height: 4),
                Text(
                  'Set something to save up for, like a trip, a laptop or an emergency fund, and track how close you are.',
                  textAlign: TextAlign.center,
                  style: ts(13, 500, c.muted, height: 1.4),
                ),
                const SizedBox(height: 16),
                PillButton(label: 'Add goal', icon: ms('add'), height: 48, onTap: () => showGoalEditor(context)),
              ],
            ),
          )
        else ...[
          if (active.isNotEmpty)
            KaasiCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Saved so far', style: ts(13, 600, c.muted)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(_amt(store, totalSaved), maxLines: 1, style: ts(28, 800, c.text, spacing: -0.8)),
                  ),
                  const SizedBox(height: 4),
                  Text('of ${_amt(store, totalTarget)} across ${active.length} ${active.length == 1 ? 'goal' : 'goals'}', style: ts(13, 500, c.muted)),
                  const SizedBox(height: 12),
                  _Bar(value: totalTarget <= 0 ? 0 : (totalSaved / totalTarget).clamp(0.0, 1.0), color: c.pos),
                ],
              ),
            ),
          if (active.isNotEmpty) ...[const SizedBox(height: 14), _list(active)],
          if (done.isNotEmpty) ...[const SizedBox(height: 18), const SectionLabel('Reached'), const SizedBox(height: 8), _list(done)],
        ],
      ],
    );
  }

  Widget _list(List<Goal> items) => Builder(
    builder: (context) => KaasiCard(
      radius: 24,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) Divider(height: 1, color: context.c.border), GoalRow(goal: items[i])],
        ],
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(999),
    child: Stack(
      children: [
        Container(height: 8, color: context.c.surface2),
        FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          child: Container(height: 8, color: color),
        ),
      ],
    ),
  );
}

/// One goal: icon, name, progress and what is left.
class GoalRow extends StatelessWidget {
  const GoalRow({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final sw = c.swatch(goal.hue);
    final need = goal.monthlyNeeded(_today());
    final line = goal.isDone
        ? 'Goal reached'
        : ['${_amt(store, goal.remaining)} to go', if (goal.targetDate != null) 'by ${DateFormat('d MMM yyyy').format(goal.targetDate!)}'].join(' · ');
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => isDesktop(context)
            ? showKaasiSheet<void>(context, (_) => GoalDetail(goalId: goal.id))
            : Navigator.of(context).push(MaterialPageRoute(builder: (_) => GoalScreen(goalId: goal.id))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(icon: ms(goal.icon), swatch: sw),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(goal.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                        const SizedBox(height: 2),
                        Text(
                          '${_amt(store, goal.saved)} of ${_amt(store, goal.target)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, 500, c.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('${(goal.progress * 100).floor()}%', style: ts(16, 800, goal.isDone ? c.pos : c.text)),
                ],
              ),
              const SizedBox(height: 10),
              _Bar(value: goal.progress, color: goal.isDone ? c.pos : sw.fg),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(need == null ? line : '$line · save ${_amt(store, need)} a month', style: ts(12, 600, c.muted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A goal's progress, what was put in, and buttons to add or take out.
class GoalScreen extends StatelessWidget {
  const GoalScreen({super.key, required this.goalId});
  final String goalId;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [GoalDetail(goalId: goalId)],
      ),
    ),
  );
}

/// What a goal's page holds. A page on the phone, a dialog on a wide screen.
class GoalDetail extends StatelessWidget {
  const GoalDetail({super.key, required this.goalId});
  final String goalId;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final raw = store.goals.where((g) => g.id == goalId).firstOrNull;
    if (raw == null) {
      return Row(
        children: [
          RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
          const SizedBox(width: 12),
          Expanded(child: Text('This goal was deleted.', style: ts(15, 600, c.muted))),
        ],
      );
    }
    final goal = store.goalView(raw);
    final sw = c.swatch(goal.hue);
    final need = goal.monthlyNeeded(_today());
    final history = [...goal.savings]..sort((a, b) => b.date.compareTo(a.date));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
            const SizedBox(width: 12),
            Expanded(
              child: Text(goal.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(24, 800, c.text, spacing: -0.5)),
            ),
            RoundIconButton(
              icon: ms('edit'),
              label: 'Edit goal',
              onTap: () => showGoalEditor(context, goal: raw),
            ),
          ],
        ),
        const SizedBox(height: 16),
        KaasiCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(icon: ms(goal.icon), swatch: sw, size: 52, iconSize: 26, radius: 17),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(goal.isDone ? 'Goal reached' : 'Saved', style: ts(13, 600, goal.isDone ? c.pos : c.muted)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(_amt(store, goal.saved), maxLines: 1, style: ts(28, 800, c.text, spacing: -0.8)),
                        ),
                      ],
                    ),
                  ),
                  Text('${(goal.progress * 100).floor()}%', style: ts(20, 800, goal.isDone ? c.pos : sw.fg)),
                ],
              ),
              const SizedBox(height: 14),
              _Bar(value: goal.progress, color: goal.isDone ? c.pos : sw.fg),
              const SizedBox(height: 10),
              Text(
                goal.isDone ? 'Target ${_amt(store, goal.target)}' : '${_amt(store, goal.remaining)} to go of ${_amt(store, goal.target)}',
                style: ts(13, 600, c.muted),
              ),
              if (goal.targetDate != null) ...[
                const SizedBox(height: 2),
                Text('Target date ${DateFormat('d MMM yyyy').format(goal.targetDate!)}', style: ts(13, 500, c.muted)),
              ],
              if (need != null) ...[const SizedBox(height: 2), Text('Save ${_amt(store, need)} a month to make it', style: ts(13, 700, c.link))],
              if (goal.note.isNotEmpty) ...[const SizedBox(height: 10), Text(goal.note, style: ts(13, 500, c.muted, height: 1.4))],
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PillButton(label: 'Add money', onTap: () => showGoalMoneySheet(context, raw)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PillButton(label: 'Take out', primary: false, onTap: raw.saved <= 0 ? null : () => showGoalMoneySheet(context, raw, takeOut: true)),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const SectionLabel('History'),
        const SizedBox(height: 8),
        if (history.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(child: Text('Nothing added yet.', style: ts(14, 500, c.muted))),
          )
        else
          KaasiCard(
            radius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final s in history)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(DateFormat('EEE d MMM yyyy').format(s.date), style: ts(14, 600, c.text)),
                              if (s.note.isNotEmpty) Text(s.note, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                            ],
                          ),
                        ),
                        Text('${s.amount < 0 ? '−' : '+'}${_amt(store, s.amount.abs())}', style: ts(14, 800, s.amount < 0 ? c.warn : c.pos)),
                        IconButton(
                          tooltip: 'Remove',
                          onPressed: () async {
                            if (s.id.startsWith('e:')) {
                              // A transfer from an account: removing it puts the money back there.
                              final yes = await confirmAction(
                                context,
                                title: 'Move it back?',
                                message: '${store.money(s.amount)} goes back to the account it came from, and leaves this goal.',
                                action: 'Move back',
                              );
                              if (yes) store.deleteEntry(s.id.substring(2));
                              return;
                            }
                            store.removeGoalSaving(goal.id, s.id);
                            showToast(
                              context,
                              'Removed.',
                              onUndo: () => store.saveGoal(
                                store.goals
                                    .firstWhere((g) => g.id == goal.id)
                                    .copyWith(savings: [...store.goals.firstWhere((g) => g.id == goal.id).savings, s]),
                              ),
                            );
                          },
                          icon: AppIcon(ms('close'), size: 18, color: c.muted),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Puts money towards [goal], or takes it back out.
Future<void> showGoalMoneySheet(BuildContext context, Goal goal, {bool takeOut = false}) =>
    showKaasiSheet<void>(context, (_) => _MoneySheet(goal: goal, takeOut: takeOut));

class _MoneySheet extends StatefulWidget {
  const _MoneySheet({required this.goal, required this.takeOut});
  final Goal goal;
  final bool takeOut;

  @override
  State<_MoneySheet> createState() => _MoneySheetState();
}

class _MoneySheetState extends State<_MoneySheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late bool _out = widget.takeOut;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final v = parseAmount(_amount.text);
    final goal = store.goals.where((g) => g.id == widget.goal.id).firstOrNull ?? widget.goal;
    final ok = v != null && v > 0 && (!_out || v <= goal.saved);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(goal.name, style: ts(19, 800, c.text)),
        const SizedBox(height: 12),
        Segmented<bool>(options: const {false: 'Add money', true: 'Take out'}, value: _out, onChanged: (x) => setState(() => _out = x)),
        const SizedBox(height: 14),
        BigAmountField(
          label: _out ? 'Amount to take out' : 'Amount to add',
          controller: _amount,
          symbol: store.currency.symbol,
          onChanged: () => setState(() {}),
        ),
        if (_out && store.goalHeld(goal.id) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Money moved in from an account comes back by removing it from History.', style: ts(12, 500, c.muted)),
          ),
        if (_out && v != null && v > goal.saved)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Only ${_amt(store, goal.saved)} is saved.', style: ts(12, 600, c.warn)),
          ),
        const SizedBox(height: 10),
        TextField(
          controller: _note,
          maxLength: 60,
          style: ts(14, 500, c.text),
          decoration: InputDecoration(counterText: '', hintText: 'Note (optional)', hintStyle: ts(14, 500, c.muted)),
        ),
        const SizedBox(height: 14),
        PillButton(
          label: _out ? 'Take out' : 'Add to goal',
          onTap: !ok
              ? null
              : () {
                  final id = store.addToGoal(goal.id, _out ? -v : v, note: _note.text.trim());
                  Navigator.of(context).pop();
                  showToast(
                    context,
                    _out ? 'Took ${store.money(v)} out.' : 'Added ${store.money(v)}.',
                    onUndo: id == null ? null : () => store.removeGoalSaving(goal.id, id),
                  );
                },
        ),
      ],
    );
  }
}

/// Adds a goal, or edits [goal].
Future<void> showGoalEditor(BuildContext context, {Goal? goal}) => showKaasiSheet<void>(context, (_) => _GoalEditor(goal: goal));

class _GoalEditor extends StatefulWidget {
  const _GoalEditor({this.goal});
  final Goal? goal;

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final _name = TextEditingController(text: widget.goal?.name ?? '');
  late final _target = TextEditingController(text: widget.goal == null ? '' : groupDigits(plainAmount(widget.goal!.target)));
  late final _note = TextEditingController(text: widget.goal?.note ?? '');
  late String _icon = widget.goal?.icon ?? 'savings';
  late Hue _hue = widget.goal?.hue ?? Hue.green;
  late Hue? _custom = _hue.isCustom ? _hue : null;
  late DateTime? _date = widget.goal?.targetDate;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPicture() async {
    final icon = await showOwnIconSheet(context, current: _icon, swatch: context.c.swatch(_hue), fallback: 'savings');
    if (icon != null && mounted) setState(() => _icon = icon);
  }

  Future<void> _pickColour() async {
    final picked = await showColorPickerSheet(context, initial: (_custom ?? _hue).seed, icon: ms(_icon));
    if (picked != null && mounted) setState(() => _hue = _custom = Hue.custom(picked));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final target = parseAmount(_target.text);
    final ok = _name.text.trim().isNotEmpty && target != null && target > 0;
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(t, style: ts(12, 700, c.muted)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.goal == null ? 'New goal' : 'Edit goal', style: ts(19, 800, c.text)),
        const SizedBox(height: 14),
        Row(
          children: [
            EditableIcon(icon: _icon, swatch: c.swatch(_hue), circle: true, onTap: _pickPicture),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: c.border),
                ),
                child: TextField(
                  controller: _name,
                  autofocus: widget.goal == null,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.words,
                  onChanged: (_) => setState(() {}),
                  style: ts(16, 700, c.text),
                  decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'e.g. New laptop', hintStyle: ts(15, 500, c.muted)),
                ),
              ),
            ),
          ],
        ),
        label('TARGET'),
        BigAmountField(label: 'How much', controller: _target, symbol: store.currency.symbol, autofocus: false, onChanged: () => setState(() {})),
        label('BY WHEN (OPTIONAL)'),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final d = await showKaasiDatePicker(
                    context,
                    initial: _date ?? DateTime(_today().year, _today().month + 6, _today().day),
                    last: DateTime(_today().year + 30),
                    title: 'Target date',
                  );
                  if (d != null && mounted) setState(() => _date = d);
                },
                child: Text(_date == null ? 'No date' : DateFormat('d MMM yyyy').format(_date!), style: ts(14, 700, c.text)),
              ),
            ),
            if (_date != null)
              IconButton(
                tooltip: 'No date',
                onPressed: () => setState(() => _date = null),
                icon: AppIcon(ms('close'), size: 18, color: c.muted),
              ),
          ],
        ),
        label('COLOUR'),
        HueRow(hue: _hue, custom: _custom, onPick: (h) => setState(() => _hue = h), onCustom: _pickColour),
        label('NOTE (OPTIONAL)'),
        TextField(
          controller: _note,
          maxLength: 120,
          style: ts(14, 500, c.text),
          decoration: InputDecoration(counterText: '', hintText: 'e.g. For the Colombo trip in June', hintStyle: ts(14, 500, c.muted)),
        ),
        const SizedBox(height: 18),
        PillButton(
          label: widget.goal == null ? 'Add goal' : 'Save',
          onTap: !ok
              ? null
              : () {
                  final old = widget.goal;
                  store.saveGoal(
                    Goal(
                      id: old?.id ?? store.newGoalId(),
                      name: _name.text.trim(),
                      icon: iconKey(_icon),
                      hue: _hue,
                      target: target,
                      targetDate: _date,
                      note: _note.text.trim(),
                      savings: old?.savings ?? const [],
                    ),
                  );
                  Navigator.of(context).pop();
                },
        ),
        if (widget.goal != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final old = widget.goal!;
              final held = store.goalHeld(old.id);
              final yes = await confirmAction(
                context,
                title: 'Delete ${old.name}?',
                message: held > 0
                    ? 'The goal is removed, and the ${store.money(held)} moved into it goes back to your accounts.'
                    : 'The goal and what you put towards it are removed. Your accounts are not touched.',
                action: 'Delete',
              );
              if (!yes || !context.mounted) return;
              // Pop the sheet and the goal page behind it.
              Navigator.of(context)
                ..pop()
                ..maybePop();
              store.deleteGoal(old.id);
              showToast(context, 'Deleted ${old.name}.', onUndo: held > 0 ? null : () => store.saveGoal(old));
            },
            child: Text('Delete goal', style: ts(15, 700, c.warn)),
          ),
        ],
      ],
    );
  }
}
