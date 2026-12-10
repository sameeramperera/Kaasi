import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/capture_rules.dart';
import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../services/notification_capture.dart';
import '../widgets/category_picker.dart';
import '../widgets/common.dart';
import 'new_category_sheet.dart' show showNewCategorySheet;
import 'templates_screen.dart';

/// A phone page with a back button, a title and [children].
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.onAdd, required this.addLabel, required this.children});
  final String title;
  final VoidCallback onAdd;
  final String addLabel;
  final List<Widget> children;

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
                Expanded(child: Text(title, style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(icon: ms('add'), label: addLabel, onTap: onAdd),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

// ── Linked accounts ──

class AccountLinksScreen extends StatelessWidget {
  const AccountLinksScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      _Page(title: 'Linked accounts', addLabel: 'Link a number', onAdd: () => showAccountLinkSheet(context), children: const [AccountLinksBody()]);
}

/// Found numbers to link, then the links by account.
class AccountLinksBody extends StatelessWidget {
  const AccountLinksBody({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final found = store.unlinkedNumbers();
    final accounts = [
      for (final a in store.moneyAccounts)
        if (store.linksOf(a.id).isNotEmpty) a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Link the last digits of a card or account number to an account. A bank message with that number goes to that account in Review.',
          style: ts(13, 500, c.muted, height: 1.4),
        ),
        if (found.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('FOUND IN YOUR MESSAGES', style: ts(12, 700, c.muted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final n in found)
                ChoiceChipPill(
                  label: '+ ••$n',
                  selected: false,
                  onTap: () => showAccountLinkSheet(context, digits: n),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (accounts.isEmpty)
          _Empty(
            icon: 'credit_card',
            title: 'No linked numbers yet',
            text: 'Add the last 4 digits of each card and account, as your bank writes them, like **6789.',
            action: 'Link a number',
            onTap: () => showAccountLinkSheet(context),
          )
        else
          KaasiCard(
            radius: 24,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < accounts.length; i++) ...[if (i > 0) Divider(height: 1, color: c.border), _LinkRow(account: accounts[i])],
              ],
            ),
          ),
      ],
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.account});
  final Account account;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final a = account;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconTile(icon: a.icon, swatch: c.swatch(a.hue)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final l in store.linksOf(a.id))
                      ChoiceChipPill(
                        label: '••${l.digits}',
                        selected: true,
                        onTap: () => showAccountLinkSheet(context, link: l),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Links [digits] (or edits [link]) to an account.
Future<void> showAccountLinkSheet(BuildContext context, {AccountLink? link, String? digits}) =>
    showKaasiSheet<void>(context, (_) => _LinkSheet(link: link, digits: digits ?? link?.digits));

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({this.link, this.digits});
  final AccountLink? link;
  final String? digits;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  late final _digits = TextEditingController(text: widget.digits ?? '');
  late String? _account = widget.link?.accountId;

  @override
  void dispose() {
    _digits.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final digits = _digits.text.trim();
    final ok = RegExp(r'^\d{3,6}$').hasMatch(digits) && _account != null;
    final taken = store.accountLinks.where((l) => l.digits == digits && l.id != widget.link?.id).firstOrNull;
    final takenBy = taken == null ? null : store.accounts.where((a) => a.id == taken.accountId).firstOrNull?.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.link == null ? 'Link a number' : 'Edit link', style: ts(19, 800, c.text)),
        const SizedBox(height: 6),
        Text('The last digits of the card or account, as the bank writes them.', style: ts(13, 500, c.muted, height: 1.4)),
        const SizedBox(height: 14),
        _Field(
          child: TextField(
            controller: _digits,
            autofocus: widget.digits == null,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            onChanged: (_) => setState(() {}),
            style: ts(18, 800, c.text, spacing: 2),
            decoration: InputDecoration(border: InputBorder.none, prefixText: '••  ', prefixStyle: ts(18, 800, c.muted), hintText: '6789', hintStyle: ts(18, 700, c.muted)),
          ),
        ),
        if (takenBy != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Now linked to $takenBy. Saving moves it.', style: ts(12, 600, c.warn)),
          ),
        const SizedBox(height: 16),
        Text('ACCOUNT', style: ts(12, 700, c.muted)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final a in store.moneyAccounts) ChoiceChipPill(label: a.name, selected: _account == a.id, onTap: () => setState(() => _account = a.id))],
        ),
        const SizedBox(height: 20),
        PillButton(
          label: 'Save',
          onTap: !ok
              ? null
              : () {
                  final name = store.accounts.firstWhere((a) => a.id == _account).name;
                  final n = store.saveLink(AccountLink(id: widget.link?.id ?? store.newLinkId(), digits: digits, accountId: _account!));
                  Navigator.of(context).pop();
                  showToast(context, n == 0 ? 'Linked ••$digits to $name.' : 'Linked ••$digits to $name. Moved $n waiting in Review.');
                },
        ),
        if (widget.link != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              final l = widget.link!;
              store.deleteLink(l.id);
              Navigator.of(context).pop();
              showToast(context, 'Unlinked ••${l.digits}.', onUndo: () => store.saveLink(l));
            },
            child: Text('Unlink', style: ts(15, 700, c.warn)),
          ),
        ],
      ],
    );
  }
}

// ── Rules ──

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) => _Page(title: 'Rules', addLabel: 'Add rule', onAdd: () => showRuleSheet(context), children: const [RulesBody()]);
}

String ruleSummary(KaasiStore store, CaptureRule r) {
  final cat = store.category(r.categoryId);
  final parent = cat?.parentId == null ? null : store.category(cat!.parentId);
  return [if ((r.rename ?? '').trim().isNotEmpty) 'Call it ${r.rename}', if (cat != null) parent == null ? cat.name : '${parent.name} › ${cat.name}'].join(' · ');
}

class RulesBody extends StatelessWidget {
  const RulesBody({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'When a captured payment mentions a word, give the shop a clean name and pick its category. A template\'s own category wins over a rule.',
          style: ts(13, 500, c.muted, height: 1.4),
        ),
        const SizedBox(height: 16),
        if (store.rules.isEmpty)
          _Empty(
            icon: 'tune',
            title: 'No rules yet',
            text: 'For example: when it says "UBER", call it Uber and put it in Transport.',
            action: 'Add rule',
            onTap: () => showRuleSheet(context),
          )
        else
          KaasiCard(
            radius: 24,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                children: [
                  for (var i = 0; i < store.rules.length; i++) ...[if (i > 0) Divider(height: 1, color: c.border), RuleRow(rule: store.rules[i])],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class RuleRow extends StatelessWidget {
  const RuleRow({super.key, required this.rule});
  final CaptureRule rule;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final cat = store.category(rule.categoryId);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => showRuleSheet(context, rule: rule),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconTile(icon: cat?.icon ?? ms('tune'), swatch: c.swatch(cat?.hue ?? Hue.gray)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Says "${rule.contains}"', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                    const SizedBox(height: 2),
                    Text(ruleSummary(store, rule), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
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

/// Adds a rule (starting from [contains]) or edits [rule].
Future<void> showRuleSheet(BuildContext context, {CaptureRule? rule, String? contains}) => showKaasiSheet<void>(context, (_) => _RuleSheet(rule: rule, contains: contains));

class _RuleSheet extends StatefulWidget {
  const _RuleSheet({this.rule, this.contains});
  final CaptureRule? rule;
  final String? contains;

  @override
  State<_RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends State<_RuleSheet> {
  late final _contains = TextEditingController(text: widget.rule?.contains ?? widget.contains ?? '');
  late final _rename = TextEditingController(text: widget.rule?.rename ?? '');
  late String? _category = widget.rule?.categoryId;
  late bool _income = context.read<KaasiStore>().category(widget.rule?.categoryId)?.isIncome ?? false;

  @override
  void dispose() {
    _contains.dispose();
    _rename.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final chosen = store.category(_category);
    final main = chosen == null ? null : (chosen.parentId == null ? chosen : store.category(chosen.parentId));
    final word = _contains.text.trim(), rename = _rename.text.trim();
    final ok = word.isNotEmpty && (rename.isNotEmpty || _category != null);
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(s, style: ts(12, 700, c.muted)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.rule == null ? 'New rule' : 'Edit rule', style: ts(19, 800, c.text)),
        label('WHEN PAID TO OR THE MESSAGE HAS'),
        _Field(
          child: TextField(
            controller: _contains,
            autofocus: widget.rule == null && widget.contains == null,
            maxLength: 40,
            onChanged: (_) => setState(() {}),
            style: ts(15, 600, c.text),
            decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'e.g. UBER', hintStyle: ts(15, 500, c.muted)),
          ),
        ),
        label('CALL IT (OPTIONAL)'),
        _Field(
          child: TextField(
            controller: _rename,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            style: ts(15, 600, c.text),
            decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'e.g. Uber', hintStyle: ts(15, 500, c.muted)),
          ),
        ),
        label('CATEGORY'),
        Segmented<bool>(
          options: const {false: 'Money out', true: 'Money in'},
          value: _income,
          onChanged: (v) => setState(() {
            if (v != _income) _category = null;
            _income = v;
          }),
        ),
        const SizedBox(height: 4),
        CategoryHeader(
          onNew: () async {
            final made = await showNewCategorySheet(context, income: _income);
            if (made != null && mounted) setState(() => _category = made.id);
          },
        ),
        CategoryPages(
          categories: store.categoriesFor(income: _income),
          selected: main?.id,
          onPick: (id) => setState(() => _category = main?.id == id ? null : id),
        ),
        if (main != null)
          SubcategoryRow(
            main: main,
            selected: _category,
            onPick: (id) => setState(() => _category = id),
            onAdd: () async {
              final made = await showNewCategorySheet(context, income: _income, parent: main);
              if (made != null && mounted) setState(() => _category = made.id);
            },
          ),
        const SizedBox(height: 20),
        PillButton(
          label: 'Save',
          onTap: !ok
              ? null
              : () {
                  final r = CaptureRule(id: widget.rule?.id ?? store.newRuleId(), contains: word, rename: rename.isEmpty ? null : rename, categoryId: _category);
                  final n = store.saveRule(r);
                  Navigator.of(context).pop();
                  showToast(context, n == 0 ? 'Rule saved.' : 'Rule saved. Filled in $n waiting in Review.');
                },
        ),
        if (widget.rule != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () {
              final r = widget.rule!;
              store.deleteRule(r.id);
              Navigator.of(context).pop();
              showToast(context, 'Rule deleted.', onUndo: () => store.saveRule(r));
            },
            child: Text('Delete rule', style: ts(15, 700, c.warn)),
          ),
        ],
      ],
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

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.text, required this.action, required this.onTap});
  final String icon;
  final String title;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          IconTile(icon: ms(icon), swatch: c.swatch(Hue.blue), size: 56, iconSize: 26, circle: true),
          const SizedBox(height: 14),
          Text(title, style: ts(16, 700, c.text)),
          const SizedBox(height: 4),
          Text(text, textAlign: TextAlign.center, style: ts(13, 500, c.muted, height: 1.4)),
          const SizedBox(height: 16),
          PillButton(label: action, icon: ms('add'), height: 48, onTap: onTap),
        ],
      ),
    );
  }
}

// ── Smart capture hub ──

/// Templates, linked accounts and rules in one place.
class SmartCaptureScreen extends StatefulWidget {
  const SmartCaptureScreen({super.key});

  @override
  State<SmartCaptureScreen> createState() => _SmartCaptureScreenState();
}

class _SmartCaptureScreenState extends State<SmartCaptureScreen> with WidgetsBindingObserver {
  bool? _on;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android settings.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final on = await NotificationCapture.isEnabled();
    if (mounted) setState(() => _on = on);
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    String? count(int n, String one, String many) => n == 0 ? null : '$n';
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(child: Text('Smart capture', style: ts(26, 800, c.text, spacing: -0.6))),
              ],
            ),
            const SizedBox(height: 8),
            Text('Kaasi reads payment notifications from your bank and puts them in Review. Teach it here how to fill them in.', style: ts(13, 500, c.muted, height: 1.4)),
            if (_on == false) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                decoration: BoxDecoration(color: c.warn.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(18)),
                child: Row(
                  children: [
                    AppIcon(ms('notifications_off'), size: 20, color: c.warn),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Notification access is off, so nothing is captured.', style: ts(13, 700, c.warn))),
                    TextButton(
                      onPressed: NotificationCapture.openSettings,
                      child: Text('Turn on', style: ts(14, 800, c.link)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            KaasiCard(
              radius: 24,
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Column(
                  children: [
                    _HubRow(
                      icon: 'sms',
                      hue: Hue.blue,
                      title: 'Templates',
                      sub: 'Teach Kaasi the messages your bank sends',
                      count: count(store.templates.length, 'template', 'templates'),
                      onTap: () => _open(const TemplatesScreen()),
                    ),
                    Divider(height: 1, color: c.border),
                    _HubRow(
                      icon: 'credit_card',
                      hue: Hue.purple,
                      title: 'Linked accounts',
                      sub: 'Link bank accounts and cards',
                      count: count(store.accountLinks.length, 'number', 'numbers'),
                      onTap: () => _open(const AccountLinksScreen()),
                    ),
                    Divider(height: 1, color: c.border),
                    _HubRow(
                      icon: 'tune',
                      hue: Hue.teal,
                      title: 'Rules',
                      sub: 'Automate merchants and categories',
                      count: count(store.rules.length, 'rule', 'rules'),
                      onTap: () => _open(const RulesScreen()),
                    ),
                    Divider(height: 1, color: c.border),
                    _HubRow(
                      icon: 'science',
                      hue: Hue.orange,
                      title: 'Test a message',
                      sub: 'See which template catches it, then fire it',
                      onTap: () => openTemplateTester(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HubRow extends StatelessWidget {
  const _HubRow({required this.icon, required this.hue, required this.title, required this.sub, required this.onTap, this.count});
  final String icon;
  final Hue hue;
  final String title;
  final String sub;
  final String? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              IconTile(icon: ms(icon), swatch: c.swatch(hue), size: 44, circle: true),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ts(16, 700, c.text)),
                    const SizedBox(height: 2),
                    Text(sub, style: ts(13, 500, c.muted)),
                  ],
                ),
              ),
              if (count != null) ...[const SizedBox(width: 8), Text(count!, style: ts(12, 600, c.muted))],
              const SizedBox(width: 6),
              AppIcon(ms('chevron_right'), size: 16, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}
