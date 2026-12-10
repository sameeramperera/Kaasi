import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/capture_rules.dart';
import '../data/kaasi_store.dart';
import '../data/message_template.dart';
import '../data/models.dart';
import '../platform/platform.dart';
import '../services/notification_capture.dart';
import 'capture_screens.dart';
import 'new_category_sheet.dart' show showNewCategorySheet;
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';

/// Opens the editor: a page on the phone, a dialog on a wide screen. [sample] starts a new one from a message.
Future<void> openTemplateEditor(BuildContext context, {MessageTemplate? template, String? sample}) {
  final editor = TemplateEditor(template: template, sample: sample);
  if (isDesktop(context)) return showKaasiSheet<void>(context, (_) => editor);
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (ctx) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [editor]),
        ),
      ),
    ),
  );
}

/// Opens the message tester: a page on the phone, a dialog on a wide screen.
Future<void> openTemplateTester(BuildContext context) {
  if (isDesktop(context)) return showKaasiSheet<void>(context, (_) => const TemplateTester());
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (ctx) => const Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 12, 20, 32), child: TemplateTester()),
        ),
      ),
    ),
  );
}

/// One line about what a template fills in.
String templateSummary(KaasiStore store, MessageTemplate t) {
  final cat = store.category(t.categoryId);
  final parent = cat?.parentId == null ? null : store.category(cat!.parentId);
  final account = store.accounts.where((a) => a.id == t.accountId).firstOrNull;
  final to = store.accounts.where((a) => a.id == t.toAccountId).firstOrNull;
  if (t.isTransfer) return ['Transfer', '${account?.name ?? 'Linked account'} → ${to?.name ?? '?'}'].join(' · ');
  return [t.isIncome ? 'Money in' : 'Money out', if (cat != null) parent == null ? cat.name : '${parent.name} › ${cat.name}', account?.name ?? 'Linked account'].join(' · ');
}

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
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
                Expanded(child: Text('Templates', style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(icon: ms('add'), label: 'Add template', onTap: () => openTemplateEditor(context)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Teach Kaasi a message your bank sends. When one like it arrives, Review gets it with the category, account and Paid to filled in.',
              style: ts(13, 500, c.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            PillButton(label: 'Test a message', icon: ms('science'), primary: false, height: 46, onTap: () => openTemplateTester(context)),
            const SizedBox(height: 16),
            if (store.templates.isEmpty)
              const TemplatesEmpty()
            else
              KaasiCard(
                radius: 24,
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Column(children: [for (final t in store.templates) TemplateRow(template: t)]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class TemplateRow extends StatelessWidget {
  const TemplateRow({super.key, required this.template});
  final MessageTemplate template;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final t = template;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => openTemplateEditor(context, template: t),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconTile(icon: ms('sms'), swatch: c.swatch(t.isIncome ? Hue.green : Hue.blue)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                    const SizedBox(height: 2),
                    Text(templateSummary(store, t), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                  ],
                ),
              ),
              AppIcon(ms('chevron_right'), size: 16, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class TemplatesEmpty extends StatelessWidget {
  const TemplatesEmpty({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          IconTile(icon: ms('sms'), swatch: c.swatch(Hue.blue), size: 56, iconSize: 26, circle: true),
          const SizedBox(height: 14),
          Text('No templates yet', style: ts(16, 700, c.text)),
          const SizedBox(height: 4),
          Text(
            'Paste a message your bank sends for every card payment, mark the amount and the shop, and choose the category.',
            textAlign: TextAlign.center,
            style: ts(13, 500, c.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          PillButton(label: 'Add template', icon: ms('add'), height: 48, onTap: () => openTemplateEditor(context)),
        ],
      ),
    );
  }
}

/// Paste a message, mark its changing parts, then choose what to fill in.
class TemplateEditor extends StatefulWidget {
  const TemplateEditor({super.key, this.template, this.sample});
  final MessageTemplate? template;
  final String? sample;

  @override
  State<TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends State<TemplateEditor> {
  late final _paste = TextEditingController(text: widget.sample ?? '');
  late final _name = TextEditingController(text: widget.template?.name ?? '');
  late final _party = TextEditingController(text: widget.template?.party ?? '');

  /// Null while pasting.
  late String? _sample = widget.template?.sample;
  late List<Slot> _slots = widget.template?.slots ?? const [];
  late MoneyWay _way = switch (widget.template) {
    null => MoneyWay.out,
    final t when t.isTransfer => MoneyWay.transfer,
    final t => t.isIncome ? MoneyWay.inn : MoneyWay.out,
  };

  /// The word that chose [_way], e.g. debited.
  String? _word;

  /// Null: the account linked to the number in the message.
  late String? _account = widget.template?.accountId;
  late String? _to = widget.template?.toAccountId;
  late String? _category = widget.template?.categoryId;
  TextSelection? _selection;

  @override
  void initState() {
    super.initState();
    if (widget.template == null && (widget.sample ?? '').trim().isNotEmpty) _mark();
  }

  @override
  void dispose() {
    _paste.dispose();
    _name.dispose();
    _party.dispose();
    super.dispose();
  }

  void _mark() {
    final text = _paste.text.trim();
    if (text.isEmpty) return;
    final slots = guessSlots(text);
    final party = slots.where((s) => s.kind == SlotKind.party).firstOrNull;
    setState(() {
      _sample = text;
      _slots = slots;
      _selection = null;
      if (_name.text.trim().isEmpty) _name.text = party == null ? 'Bank message' : 'Payments like ${text.substring(party.start, party.end)}';
      if (widget.template == null) {
        final w = moneyWord(text);
        _word = w?.$2;
        if (w != null && w.$1 != _way) {
          _way = w.$1;
          _category = null;
        }
      }
    });
  }

  /// Marks the selected text as [kind]; null makes it fixed text again.
  void _markSelection(SlotKind? kind) {
    final sel = _selection;
    if (sel == null || sel.isCollapsed) return;
    var start = sel.start, end = sel.end;
    final text = _sample!;
    // Trim spaces at the edges of the selection.
    while (start < end && text[start].trim().isEmpty) {
      start++;
    }
    while (end > start && text[end - 1].trim().isEmpty) {
      end--;
    }
    if (start >= end) return;
    setState(() {
      _slots = [
        for (final s in _slots)
          if (s.end <= start || s.start >= end)
            if (kind == null || kind == SlotKind.skip || s.kind != kind) s,
        if (kind != null) Slot(start, end, kind),
      ]..sort((a, b) => a.start.compareTo(b.start));
      _selection = null;
    });
  }

  MessageTemplate? _build(KaasiStore store) {
    final sample = _sample;
    if (sample == null) return null;
    final party = _party.text.trim();
    return MessageTemplate(
      id: widget.template?.id ?? store.newTemplateId(),
      name: _name.text.trim().isEmpty ? 'Bank message' : _name.text.trim(),
      sample: sample,
      slots: _slots,
      isIncome: _way == MoneyWay.inn,
      isTransfer: _way == MoneyWay.transfer,
      accountId: _account,
      toAccountId: _way == MoneyWay.transfer ? _to : null,
      categoryId: _way == MoneyWay.transfer ? null : _category,
      party: party.isEmpty ? null : party,
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final sample = _sample;
    final t = _build(store);
    final read = t?.match(sample ?? '');
    final hasParty = _slots.any((s) => s.kind == SlotKind.party);

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(text, style: ts(12, 700, c.muted)),
    );

    final header = Row(
      children: [
        if (!isDesktop(context)) ...[RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()), const SizedBox(width: 12)],
        Expanded(child: Text(widget.template == null ? 'New template' : 'Edit template', style: ts(isDesktop(context) ? 19 : 26, 800, c.text, spacing: -0.4))),
      ],
    );

    if (sample == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          header,
          label('PASTE A MESSAGE FROM YOUR BANK'),
          _Box(
            child: TextField(
              controller: _paste,
              autofocus: true,
              minLines: 5,
              maxLines: 10,
              onChanged: (_) => setState(() {}),
              style: ts(14, 500, c.text, height: 1.4),
              decoration: InputDecoration(border: InputBorder.none, hintText: 'e.g. 25.00 was debited from your card ending 1234 at City Market…', hintStyle: ts(14, 500, c.muted)),
            ),
          ),
          const SizedBox(height: 16),
          PillButton(label: 'Next: mark the changing parts', onTap: _paste.text.trim().isEmpty ? null : _mark),
        ],
      );
    }

    final income = _way == MoneyWay.inn, transfer = _way == MoneyWay.transfer;
    final cats = store.categoriesFor(income: income);
    final chosen = store.category(_category);
    final main = chosen == null ? null : (chosen.parentId == null ? chosen : store.category(chosen.parentId));
    final canSave = t != null && read != null && (!transfer || (_to != null && _to != _account));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        header,
        Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Row(
            children: [
              Expanded(child: Text('THE MESSAGE', style: ts(12, 700, c.muted))),
              _SmallButton(
                icon: 'edit',
                label: 'Change',
                onTap: () => setState(() {
                  _paste.text = sample;
                  _sample = null;
                }),
              ),
            ],
          ),
        ),
        _Box(
          child: SelectableText.rich(
            TextSpan(children: _spans(sample, c)),
            style: ts(14, 500, c.text, height: 1.6),
            onSelectionChanged: (sel, _) => setState(() => _selection = sel),
          ),
        ),
        const SizedBox(height: 8),
        Text('Select text, then tap what it is. Parts that change are matched loosely; everything else must stay the same.', style: ts(12, 500, c.muted, height: 1.4)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final k in SlotKind.values) _MarkButton(label: k.label, color: _slotColor(k, c), onTap: _selection?.isCollapsed == false ? () => _markSelection(k) : null),
            _MarkButton(label: 'Fixed text', color: c.muted, onTap: _selection?.isCollapsed == false ? () => _markSelection(null) : null),
          ],
        ),
        const SizedBox(height: 12),
        if (read == null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: c.warn.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Text(_slots.any((s) => s.kind == SlotKind.amount) ? 'Kaasi cannot read an amount from the part marked Amount.' : 'Mark the amount.', style: ts(13, 700, c.warn)),
          )
        else
          _Reading(amount: store.money(read.amount), way: _way, party: read.party ?? (_party.text.trim().isEmpty ? null : _party.text.trim())),
        label('TEMPLATE NAME'),
        _Box(
          child: TextField(
            controller: _name,
            maxLength: 40,
            onChanged: (_) => setState(() {}),
            style: ts(15, 600, c.text),
            decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'e.g. Card payments', hintStyle: ts(15, 500, c.muted)),
          ),
        ),
        label('THIS MESSAGE MEANS'),
        Segmented<MoneyWay>(
          options: const {MoneyWay.out: 'Money out', MoneyWay.inn: 'Money in', MoneyWay.transfer: 'Transfer'},
          value: _way,
          fontSize: 13,
          onChanged: (v) => setState(() {
            if (v != _way) _category = null;
            _way = v;
            _word = null;
          }),
        ),
        if (_word != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'The message says "$_word", so Kaasi chose ${switch (_way) {
                MoneyWay.out => 'Money out',
                MoneyWay.inn => 'Money in',
                MoneyWay.transfer => 'Transfer',
              }}.',
              style: ts(12, 600, c.muted),
            ),
          ),
        label(transfer ? 'MOVED FROM' : (income ? 'RECEIVED INTO' : 'PAID FROM')),
        _AccountChoice(sample: sample, value: _account, auto: true, onPick: (id) => setState(() => _account = id)),
        if (transfer) ...[
          label('MOVED TO'),
          _AccountChoice(sample: sample, value: _to, auto: false, onPick: (id) => setState(() => _to = id)),
          if (_to != null && _to == _account)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Pick two different accounts.', style: ts(12, 600, c.warn)),
            ),
        ],
        if (!transfer) ...[
          Padding(
            padding: const EdgeInsets.only(top: 18, bottom: 4),
            child: Row(
              children: [
                Expanded(child: Text('CATEGORY', style: ts(12, 700, c.muted))),
                _SmallButton(
                  icon: 'add',
                  label: 'New category',
                  onTap: () async {
                    final made = await showNewCategorySheet(context, income: income);
                    if (made != null && mounted) setState(() => _category = made.id);
                  },
                ),
              ],
            ),
          ),
          CategoryPages(categories: cats, selected: main?.id, onPick: (id) => setState(() => _category = id)),
          if (main != null)
            SubcategoryRow(
              main: main,
              selected: _category,
              onPick: (id) => setState(() => _category = id),
              onAdd: () async {
                final made = await showNewCategorySheet(context, income: income, parent: main);
                if (made != null && mounted) setState(() => _category = made.id);
              },
            ),
        ],
        if (!hasParty) ...[
          label(transfer ? 'NAME IN REVIEW' : (income ? 'RECEIVED FROM' : 'PAID TO')),
          _Box(
            child: TextField(
              controller: _party,
              maxLength: 40,
              textCapitalization: TextCapitalization.words,
              style: ts(15, 600, c.text),
              decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'The same every time, e.g. Electricity board', hintStyle: ts(15, 500, c.muted)),
            ),
          ),
        ],
        const SizedBox(height: 20),
        PillButton(
          label: widget.template == null ? 'Save template' : 'Save',
          onTap: !canSave
              ? null
              : () {
                  final n = store.saveTemplate(t);
                  Navigator.of(context).pop();
                  showToast(context, n == 0 ? 'Saved ${t.name}.' : 'Saved ${t.name}. Filled in $n waiting in Review.');
                },
        ),
        if (widget.template != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final tpl = widget.template!;
              final yes = await confirmAction(context, title: 'Delete ${tpl.name}?', message: 'Messages like it will be read the usual way.', action: 'Delete');
              if (!yes || !context.mounted) return;
              Navigator.of(context).pop();
              store.deleteTemplate(tpl.id);
              showToast(context, 'Deleted ${tpl.name}.', onUndo: () => store.saveTemplate(tpl));
            },
            child: Text('Delete template', style: ts(15, 700, c.warn)),
          ),
        ],
      ],
    );
  }

  Color _slotColor(SlotKind k, KaasiColors c) => switch (k) {
    SlotKind.amount => c.swatch(Hue.green).fg,
    SlotKind.party => c.swatch(Hue.blue).fg,
    SlotKind.skip => c.swatch(Hue.orange).fg,
  };

  List<InlineSpan> _spans(String text, KaasiColors c) {
    final out = <InlineSpan>[];
    var at = 0;
    for (final s in _slots) {
      if (s.start > at) out.add(TextSpan(text: text.substring(at, s.start)));
      final color = _slotColor(s.kind, c);
      out.add(
        TextSpan(
          text: text.substring(s.start, s.end),
          style: TextStyle(color: color, fontWeight: FontWeight.w800, backgroundColor: color.withValues(alpha: 0.14)),
        ),
      );
      at = s.end;
    }
    if (at < text.length) out.add(TextSpan(text: text.substring(at)));
    return out;
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }
}

class _MarkButton extends StatelessWidget {
  const _MarkButton({required this.label, required this.color, required this.onTap});
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Material(
      color: color.withValues(alpha: on ? 0.14 : 0.06),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(label, style: ts(13, 800, on ? color : color.withValues(alpha: 0.45))),
        ),
      ),
    );
  }
}

/// Paste any message to see which template catches it, then fire it as a notification.
class TemplateTester extends StatefulWidget {
  const TemplateTester({super.key});

  @override
  State<TemplateTester> createState() => _TemplateTesterState();
}

class _TemplateTesterState extends State<TemplateTester> {
  final _text = TextEditingController();
  final _title = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    _title.dispose();
    super.dispose();
  }

  void _fire(KaasiStore store) {
    final text = _text.text.trim(), title = _title.text.trim();
    final now = DateTime.now();
    final id = 'test${now.millisecondsSinceEpoch}';
    // Kaasi's own notifications aren't captured, so the message goes through capture here.
    if (!isBrowser) NotificationCapture.test(title.isEmpty ? 'Test message' : title, text);
    store.importNotices([
      {'id': id, 'app': 'Test message', 'title': title, 'text': text, 'time': now.millisecondsSinceEpoch},
    ]);
    final d = store.detections.where((x) => x.id == id).firstOrNull;
    if (d == null) return showToast(context, 'Fired. Kaasi ignored it, so nothing went to Review.');
    showToast(context, 'Fired. Review has ${d.merchant}, ${store.money(d.amount)}.', onUndo: () => store.ignoreDetection(d));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final text = _text.text.trim(), title = _title.text.trim();
    final d = text.isEmpty ? null : store.readCaptured('preview', 'Test message', title, text, DateTime.now());
    final t = text.isEmpty ? null : store.templateFor(title, text);

    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(s, style: ts(12, 700, c.muted)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (!isDesktop(context)) ...[RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()), const SizedBox(width: 12)],
            Expanded(child: Text('Test a message', style: ts(isDesktop(context) ? 19 : 26, 800, c.text, spacing: -0.4))),
          ],
        ),
        const SizedBox(height: 8),
        Text('Paste or type any message. Kaasi shows which template catches it as you type. Fire it to send it through like a real one.', style: ts(13, 500, c.muted, height: 1.4)),
        if (store.templates.isNotEmpty) ...[
          label("START FROM A TEMPLATE'S MESSAGE"),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final x in store.templates) ChoiceChipPill(label: x.name, selected: false, onTap: () => setState(() => _text.text = x.sample))],
          ),
        ],
        label('THE MESSAGE'),
        _Box(
          child: TextField(
            controller: _text,
            minLines: 5,
            maxLines: 12,
            onChanged: (_) => setState(() {}),
            style: ts(14, 500, c.text, height: 1.4),
            decoration: InputDecoration(border: InputBorder.none, hintText: 'e.g. 1,200.00 was credited to your account ending 1234 from John…', hintStyle: ts(14, 500, c.muted)),
          ),
        ),
        label('NOTIFICATION TITLE (OPTIONAL)'),
        _Box(
          child: TextField(
            controller: _title,
            maxLength: 60,
            onChanged: (_) => setState(() {}),
            style: ts(15, 600, c.text),
            decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'Some banks put the amount here', hintStyle: ts(15, 500, c.muted)),
          ),
        ),
        if (text.isNotEmpty) ...[const SizedBox(height: 16), _TestResult(detection: d, template: t)],
        const SizedBox(height: 16),
        PillButton(label: isBrowser ? 'Fire it to Review' : 'Fire notification', icon: ms('notifications'), onTap: text.isEmpty ? null : () => _fire(store)),
        if (text.isNotEmpty && t == null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => openTemplateEditor(context, sample: text),
            child: Text('Make a template from it', style: ts(15, 700, c.link)),
          ),
        ],
      ],
    );
  }
}

class _TestResult extends StatelessWidget {
  const _TestResult({required this.detection, required this.template});
  final Detection? detection;
  final MessageTemplate? template;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final d = detection;
    final (icon, color, bg, head, sub) = switch ((d, template)) {
      (_, final MessageTemplate t) => ('task_alt', c.pos, c.posTint, 'Caught by "${t.name}"', 'Review gets it filled in like this:'),
      (Detection(), null) => ('info', c.link, c.surface2, 'No template catches this', 'Kaasi reads it the usual way:'),
      _ => ('warning', c.warn, c.warn.withValues(alpha: 0.12), 'Nothing catches this', 'Kaasi would ignore it. Make a template so it gets caught.'),
    };
    final cat = store.category(d?.suggestedCategoryId);
    final parent = cat?.parentId == null ? null : store.category(cat!.parentId);
    final account = store.accounts.where((a) => a.id == d?.accountId).firstOrNull;
    Widget row(String k, String v) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 92, child: Text(k, style: ts(13, 600, c.muted))),
          Expanded(child: Text(v, style: ts(14, 700, c.text))),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(ms(icon), size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(head, style: ts(15, 800, color))),
            ],
          ),
          const SizedBox(height: 4),
          Text(sub, style: ts(13, 500, c.muted, height: 1.35)),
          if (d != null) ...[
            row(d.isIncome ? 'Money in' : 'Money out', store.money(d.amount)),
            row(d.isIncome ? 'From' : 'Paid to', d.merchant),
            row('Category', cat == null ? 'Not chosen' : (parent == null ? cat.name : '${parent.name} › ${cat.name}')),
            row(d.isIncome ? 'Into' : 'From', account?.name ?? '—'),
          ],
        ],
      ),
    );
  }
}

/// Accounts to pick, each with its linked numbers; [auto] adds "the number in the message".
class _AccountChoice extends StatelessWidget {
  const _AccountChoice({required this.sample, required this.value, required this.auto, required this.onPick});
  final String sample;
  final String? value;
  final bool auto;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final linked = store.linkedAccount(sample);
    final linkedName = store.accounts.where((a) => a.id == linked).firstOrNull?.name;
    final numbers = maskedNumbers(sample);
    final unlinked = numbers.where((n) => !store.accountLinks.any((l) => l.digits == n)).firstOrNull;
    String chip(Account a) {
      final digits = store.linksOf(a.id).map((l) => '••${l.digits}').join(' ');
      return digits.isEmpty ? a.name : '${a.name} $digits';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (auto) ChoiceChipPill(label: 'By the number in the message', selected: value == null, onTap: () => onPick(null)),
            for (final a in store.moneyAccounts) ChoiceChipPill(label: chip(a), selected: value == a.id, onTap: () => onPick(a.id)),
          ],
        ),
        if (auto && value == null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  linkedName != null
                      ? 'This message goes to $linkedName. Each message goes to the account linked to its number.'
                      : unlinked != null
                      ? 'No account is linked to ••$unlinked yet, so Kaasi guesses.'
                      : 'Kaasi found no card or account number here, so it guesses.',
                  style: ts(12, 600, linkedName != null ? c.pos : c.muted, height: 1.35),
                ),
              ),
              if (linkedName == null && unlinked != null)
                TextButton(
                  onPressed: () => showAccountLinkSheet(context, digits: unlinked),
                  child: Text('Link ••$unlinked', style: ts(13, 700, c.link)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// What Kaasi read from the sample: the amount big, the label small.
class _Reading extends StatelessWidget {
  const _Reading({required this.amount, required this.way, required this.party});
  final String amount;
  final MoneyWay way;
  final String? party;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (sign, color) = switch (way) {
      MoneyWay.out => ('−', c.text),
      MoneyWay.inn => ('+', c.pos),
      MoneyWay.transfer => ('', c.text),
    };
    final verb = switch (way) {
      MoneyWay.out => 'Paid to',
      MoneyWay.inn => 'Received from',
      MoneyWay.transfer => 'Moved as',
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: c.posTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.pos.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(ms('check'), size: 14, color: c.pos),
              const SizedBox(width: 4),
              Text('Kaasi reads', style: ts(11, 600, c.muted)),
            ],
          ),
          const SizedBox(height: 4),
          Text('$sign$amount', style: ts(26, 800, color, spacing: -0.6)),
          if (party != null) ...[
            const SizedBox(height: 2),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '$verb ', style: ts(14, 500, c.muted)),
                  TextSpan(text: party, style: ts(16, 800, c.text)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface,
      shape: StadiumBorder(side: BorderSide(color: c.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(ms(icon), size: 15, color: c.link),
              const SizedBox(width: 4),
              Text(label, style: ts(13, 700, c.link)),
            ],
          ),
        ),
      ),
    );
  }
}
