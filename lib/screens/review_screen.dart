import 'package:material_ui/material_ui.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/capture_rules.dart';
import '../data/category_split.dart';
import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../data/notice_parser.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart' show showAccountPicker;
import 'capture_screens.dart';
import 'quick_split_screen.dart';
import 'shell.dart';
import 'templates_screen.dart';

class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final n = store.detections.length;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: navClearance),
        children: [
          const ScreenHeader(title: 'Review'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              n == 0 ? 'Nothing to check right now.' : '$n ${n == 1 ? 'payment' : 'payments'} found. Check them, then add.',
              style: ts(14, 500, c.muted),
            ),
          ),
          const SizedBox(height: 16),
          if (n == 0)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(color: c.posTint, borderRadius: BorderRadius.circular(26)),
                    child: Center(child: AppIcon(ms('check'), size: 32, color: c.pos)),
                  ),
                  const SizedBox(height: 12),
                  Text('All caught up', style: ts(20, 800, c.text)),
                  const SizedBox(height: 6),
                  Text('New payments from your bank notifications\nwill show up here.', textAlign: TextAlign.center, style: ts(14, 500, c.muted)),
                ],
              ),
            )
          else
            for (final d in store.detections)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: _DetectionCard(key: ValueKey(d.id), d: d),
              ),
        ],
      ),
    );
  }
}

class _DetectionCard extends StatefulWidget {
  const _DetectionCard({super.key, required this.d});
  final Detection d;

  @override
  State<_DetectionCard> createState() => _DetectionCardState();
}

class _DetectionCardState extends State<_DetectionCard> {
  String? _pick;
  bool _none = false;

  /// Splitting the payment between the categories a rule offers.
  bool _splitting = false;
  final Map<String, double?> _typed = {};
  final Map<String, TextEditingController> _splitCtl = {};
  bool? _income;
  // Money between own accounts. On when the message says so.
  late bool _transfer =
      widget.d.toAccountId != null ||
      RegExp(r'own account|self[- ]?transfer|between (your |own )?accounts|to your (own|savings) account', caseSensitive: false).hasMatch(widget.d.text);
  late String? _other = widget.d.toAccountId;
  late final _fee = TextEditingController(
    text: switch (feeIn(widget.d.text)) {
      final f? => groupDigits(plainAmount(f)),
      _ => '',
    },
  );
  late bool _feeOn = feeIn(widget.d.text) != null;

  @override
  void dispose() {
    _fee.dispose();
    for (final x in _splitCtl.values) {
      x.dispose();
    }
    super.dispose();
  }

  String? _account;

  // Edited name and amount; null keeps what the message said.
  String? _name;
  double? _amount;

  String get _merchant => _name ?? widget.d.merchant;
  double get _value => _amount ?? widget.d.amount;

  Future<void> _edit() async {
    final label = _transfer ? 'Name' : (_income ?? widget.d.isIncome ? 'Received from' : 'Paid to');
    final out = await showKaasiSheet<(String, double)>(context, (_) => _EditPayment(label: label, name: _merchant, amount: _value));
    if (out != null && mounted) {
      setState(() {
        _name = out.$1;
        _amount = out.$2;
        if (_splitting) _syncSplit(widget.d.suggestedCategoryIds, context.read<KaasiStore>().currency.decimals);
      });
    }
  }

  void _more(KaasiStore store, Detection d) {
    showKaasiSheet(context, (ctx) {
      final c = ctx.c;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(d.source, style: ts(19, 800, c.text)),
          if (d.text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Messages like this one can arrive filled in: the category, account and Paid to you choose once.', style: ts(14, 500, c.muted, height: 1.4)),
            const SizedBox(height: 12),
            PillButton(
              label: 'Make a template from this message',
              icon: ms('sms'),
              onTap: () {
                Navigator.of(ctx).pop();
                openTemplateEditor(context, sample: d.text);
              },
            ),
            const SizedBox(height: 18),
          ] else
            const SizedBox(height: 6),
          for (final n in maskedNumbers(d.text).where((n) => !store.accountLinks.any((l) => l.digits == n))) ...[
            PillButton(
              label: 'Link ••$n to an account',
              icon: ms('credit_card'),
              primary: false,
              onTap: () {
                Navigator.of(ctx).pop();
                showAccountLinkSheet(context, digits: n);
              },
            ),
            const SizedBox(height: 10),
          ],
          if (!d.isIncome) ...[
            PillButton(
              label: 'Split this bill',
              icon: ms('call_split'),
              primary: false,
              onTap: () {
                Navigator.of(ctx).pop();
                openQuickSplit(context, detection: d);
              },
            ),
            const SizedBox(height: 10),
          ],
          // Money in from someone who owes you, or out to someone you owe, settles it instead.
          for (final loan in store.accounts.where((a) => a.isLoan && !a.archived && (d.isIncome ? a.balance > 0 : a.balance < 0)).take(3)) ...[
            PillButton(
              label: d.isIncome ? '${loan.name} paid you back' : 'Paying ${loan.name} back',
              icon: ms('handshake'),
              primary: false,
              onTap: () {
                Navigator.of(ctx).pop();
                store.settleWithDetection(d, loan.id);
                showToast(context, d.isIncome ? 'Settled with ${loan.name}. Not counted as income.' : 'Paid ${loan.name} back. Not counted as spending.');
              },
            ),
            const SizedBox(height: 10),
          ],
          PillButton(
            label: 'Make a rule for ${d.merchant}',
            icon: ms('tune'),
            primary: false,
            onTap: () {
              Navigator.of(ctx).pop();
              showRuleSheet(context, contains: d.merchant);
            },
          ),
          const SizedBox(height: 18),
          Text("If ${d.source} isn't a bank, card or wallet app, Kaasi can stop reading its notifications.", style: ts(14, 500, c.muted, height: 1.4)),
          const SizedBox(height: 16),
          PillButton(
            label: "Don't read ${d.source}",
            primary: false,
            onTap: () {
              Navigator.of(ctx).pop();
              store.muteApp(d.source);
              showToast(context, "Kaasi won't read ${d.source} again. Undo in Settings.");
            },
          ),
        ],
      );
    });
  }

  double get _feeValue => _feeOn ? (parseAmount(_fee.text) ?? 0) : 0;

  Widget _chargeRow(KaasiColors c, KaasiStore store, bool income) {
    if (!_feeOn) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
          onPressed: () => setState(() => _feeOn = true),
          icon: AppIcon(ms('add'), size: 16, color: c.link),
          label: Text('Add a charge', style: ts(13, 700, c.link)),
        ),
      );
    }
    final f = _feeValue, a = _value;
    final summary = f <= 0
        ? null
        : (_transfer || !income
              ? 'You pay ${store.money(a + f)} in total.'
              : (f >= a ? 'The charge is more than the amount.' : 'You keep ${store.money(a - f)}.'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              IconTile(icon: ms('receipt_long'), swatch: c.swatch(Hue.orange), size: 30, iconSize: 16, circle: true),
              const SizedBox(width: 10),
              Expanded(child: Text('Charge', style: ts(14, 700, c.text))),

              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56, maxWidth: 130),
                child: IntrinsicWidth(
                  child: TextField(
                    controller: _fee,
                    inputFormatters: [AmountInputFormatter()],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textAlign: TextAlign.right,
                    onChanged: (_) => setState(() {}),
                    style: ts(15, 800, c.text),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      hintText: '0',
                      hintStyle: ts(15, 800, c.muted.withValues(alpha: 0.5)),
                      prefixText: '${store.currency.symbol} ',
                      prefixStyle: ts(14, 600, c.muted),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove charge',
                onPressed: () => setState(() {
                  _feeOn = false;
                  _fee.clear();
                }),
                icon: AppIcon(ms('close'), size: 16, color: c.muted),
              ),
            ],
          ),
        ),
        if (summary != null)
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 6),
            child: Text(summary, style: ts(12, 600, c.muted)),
          ),
      ],
    );
  }

  TextEditingController _ctlFor(String id) => _splitCtl.putIfAbsent(id, TextEditingController.new);

  List<double> _splitAmounts(List<String> ids, int decimals) => fillShares(_value, [for (final id in ids) _typed[id]], decimals: decimals);

  /// Amounts you haven't typed follow the total and each other; the one being typed in is left alone.
  void _syncSplit(List<String> ids, int decimals, {String? editing}) {
    final a = _splitAmounts(ids, decimals);
    for (var i = 0; i < ids.length; i++) {
      if (ids[i] != editing) _ctlFor(ids[i]).text = plainAmount(a[i], decimals: decimals);
    }
  }

  String _splitStatus(KaasiStore store, List<CategoryShare> shares, bool valid) {
    if (valid) return '${store.money(_value)} of ${store.money(_value)} assigned';
    final left = _value - shares.fold<double>(0, (t, p) => t + p.amount);
    return left > 0 ? '${store.money(left)} left to assign' : 'Over by ${store.money(-left)}';
  }

  void _flip(bool income, bool toIncome) => setState(() {
    _transfer = false;
    _splitting = false;
    _income = toIncome;
    if (toIncome != income) {
      _pick = null;
      _none = false;
    }
  });

  void _tapCategory(Category? chosenMain, Category cat) => setState(() {
    _splitting = false;
    if (chosenMain?.id == cat.id) {
      _none = true;
      _pick = null;
    } else {
      _none = false;
      _pick = cat.id;
    }
  });

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final d = widget.d;
    final income = _income ?? d.isIncome;
    // A guess for the other direction doesn't apply after a flip.
    final suggested = income == d.isIncome ? store.category(d.suggestedCategoryId) : null;
    // A rule with several categories: pick one of them, or split between them.
    final offered = d.suggestedCategoryIds.length > 1 && income == d.isIncome && !_transfer ? d.suggestedCategoryIds : const <String>[];
    final splitting = offered.isNotEmpty && _splitting;
    final shares = splitting
        ? tidyShares([for (var i = 0; i < offered.length; i++) CategoryShare(offered[i], _splitAmounts(offered, store.currency.decimals)[i])])
        : const <CategoryShare>[];
    final splitValid = shares.length > 1 && (shares.fold<double>(0, (t, p) => t + p.amount) - _value).abs() < 0.005;
    final chosen = _none ? null : (_pick ?? suggested?.id);
    final chosenMain = store.mainCategory(chosen);
    final subs = chosenMain == null ? const <Category>[] : store.subcategoriesOf(chosenMain.id);
    final cats = [?suggested, ...store.categoriesFor(income: income).where((x) => x.id != suggested?.id)];
    final accountId = _account ?? d.accountId;
    final picked = store.category(chosen);
    final sw = c.swatch(picked?.hue ?? (income ? Hue.green : Hue.gray));

    // The message's account is where money left, or arrived for a "credited" message.
    final others = store.moneyAccounts.where((a) => a.id != accountId).toList();
    final otherId = _other ?? (others.isEmpty ? accountId : others.first.id);
    final fromId = d.isIncome ? otherId : accountId, toId = d.isIncome ? accountId : otherId;

    Widget direction(bool inn) {
      final on = !_transfer && income == inn;
      return _Pill(
        on: on,
        onTap: () => _flip(income, inn),
        child: _PillLabel(icon: inn ? 'south_west' : 'north_east', label: inn ? 'In' : 'Out', color: on ? (inn ? c.pos : c.link) : c.muted),
      );
    }

    final VoidCallback? add = _transfer
        ? (fromId == toId
              ? null
              : () async {
                  final changes = store.balanceChanges(kind: EntryKind.transfer, amount: _value, accountId: fromId, toAccountId: toId, fee: _feeValue);
                  if (!await confirmOverdraw(context, store, changes) || !context.mounted) return;
                  final ids = store.acceptTransfer(d, fromId: fromId, toId: toId, fee: _feeValue, amount: _value);
                  showToast(context, 'Transfer added.', onUndo: () => store.undoAccept(d, ids));
                })
        : (chosen == null && !splitting) || (splitting && !splitValid)
        ? null
        : () async {
            final changes = store.balanceChanges(kind: income ? EntryKind.income : EntryKind.expense, amount: _value, accountId: accountId, fee: _feeValue);
            if (!await confirmOverdraw(context, store, changes) || !context.mounted) return;
            final name = _merchant;
            final ids = store.acceptDetection(
              d,
              categoryId: chosen,
              accountId: accountId,
              isIncome: income,
              fee: _feeValue,
              title: _merchant,
              amount: _value,
              splits: splitting ? shares : const [],
            );
            showToast(context, '$name added.', onUndo: () => store.undoAccept(d, ids));
          };

    return KaasiCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
      radius: 28,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(
            icon: _transfer ? ms('swap_horiz') : (picked?.icon ?? ms(income ? 'south_west' : 'north_east')),
            iconColor: _transfer ? c.link : sw.fg,
            background: sw.bg,
            title: _merchant,
            subtitle: '${d.source} · ${_when(d.at, store)}',
            onEdit: _edit,
            onMore: () => _more(store, d),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: _edit,
                  child: Text(
                    _transfer ? store.money(_value) : '${income ? '+' : '−'}${store.money(_value)}',
                    style: ts(30, 800, _transfer ? c.text : (income ? c.pos : _red(c)), spacing: -0.8),
                  ),
                ),
                if (d.text.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
                    child: Text(d.text.replaceAll('\n', ' '), style: ts(12, 500, c.muted, height: 1.4), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: direction(false)),
                    const SizedBox(width: 6),
                    Expanded(child: direction(true)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _Pill(
                        on: _transfer,
                        onTap: () => setState(() => _transfer = true),
                        child: _PillLabel(icon: 'swap_horiz', label: 'Transfer', color: _transfer ? c.link : c.muted),
                      ),
                    ),
                  ],
                ),
                if (!_transfer) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(income ? 'Received into' : 'Paid from', style: ts(13, 600, c.muted)),
                      const SizedBox(width: 8),
                      Flexible(
                        child: _AccountPill(id: accountId, title: income ? 'Received into' : 'Paid from', onPick: (id) => setState(() => _account = id)),
                      ),
                    ],
                  ),
                ],
                if (_transfer) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Flexible(
                        child: _AccountPill(id: fromId, title: 'Move from', onPick: (id) => setState(() => d.isIncome ? _other = id : _account = id)),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: AppIcon(ms('arrow_forward'), size: 18, color: c.muted),
                      ),
                      Flexible(
                        child: _AccountPill(id: toId, title: 'Move to', onPick: (id) => setState(() => d.isIncome ? _account = id : _other = id)),
                      ),
                    ],
                  ),
                  if (fromId == toId)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('Pick two different accounts.', style: ts(12, 600, c.warn)),
                    ),
                ],
                const SizedBox(height: 10),
                _chargeRow(c, store, income),
                if (!_transfer) ...[
                  const SizedBox(height: 16),
                  if (offered.isNotEmpty) ...[
                    _OfferedCategories(
                      ids: offered,
                      chosen: _splitting ? null : chosen,
                      splitting: _splitting,
                      controllers: [for (final id in offered) _ctlFor(id)],
                      typedFlags: [for (final id in offered) _typed[id] != null],
                      status: _splitStatus(store, shares, splitValid),
                      onPick: (id) => setState(() {
                        _splitting = false;
                        _none = false;
                        _pick = id;
                      }),
                      onSplit: () => setState(() {
                        _splitting = true;
                        _syncSplit(offered, store.currency.decimals);
                      }),
                      onTyped: (i, t) => setState(() {
                        _typed[offered[i]] = t.trim().isEmpty ? null : parseAmount(t);
                        _syncSplit(offered, store.currency.decimals, editing: offered[i]);
                      }),
                    ),
                    const SizedBox(height: 10),
                  ],
                  _CategoryHint(reason: suggested != null && _pick == null && !_none ? (d.reason ?? 'Suggested') : null, nothingChosen: chosen == null),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
          if (!_transfer) _BubblePages(categories: cats, selected: chosenMain?.id, onTap: (cat) => _tapCategory(chosenMain, cat)),
          if (subs.isNotEmpty && !_transfer) _SubChips(main: chosenMain!, subs: subs, chosen: chosen, onPick: (id) => setState(() => _pick = id)),
          const SizedBox(height: 14),
          _Actions(addLabel: _transfer ? 'Add transfer' : (income ? 'Add income' : 'Add expense'), onAdd: add, onIgnore: () => store.ignoreDetection(d)),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.icon,
    required this.iconColor,
    required this.background,
    required this.title,
    required this.subtitle,
    required this.onEdit,
    required this.onMore,
  });
  final String icon;
  final Color iconColor;
  final Color background;
  final String title;
  final String subtitle;
  final VoidCallback onEdit;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: background, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AppIcon(icon, size: 22, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onEdit,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(16, 800, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(subtitle, style: ts(12, 500, c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ),
        IconButton(
          onPressed: onEdit,
          tooltip: 'Edit name and amount',
          icon: AppIcon(ms('edit'), size: 20, color: c.muted),
        ),
        IconButton(
          onPressed: onMore,
          tooltip: 'More',
          icon: AppIcon(ms('more_horiz'), size: 22, color: c.muted),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.child, required this.onTap, this.on = false});
  final Widget child;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: on ? c.accentTint : c.surface2,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Center(widthFactor: 1, child: child),
        ),
      ),
    );
  }
}

class _PillLabel extends StatelessWidget {
  const _PillLabel({required this.icon, required this.label, required this.color});
  final String icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppIcon(ms(icon), size: 14, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: Text(label, style: ts(13, 700, color), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ],
  );
}

class _AccountPill extends StatelessWidget {
  const _AccountPill({required this.id, required this.title, required this.onPick});
  final String id;
  final String title;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final a = context.watch<KaasiStore>().accounts.where((x) => x.id == id).firstOrNull;
    return _Pill(
      onTap: () async {
        final picked = await showAccountPicker(context, title: title, current: id);
        if (picked != null) onPick(picked);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (a != null) ...[AppIcon(a.icon, size: 15, color: c.swatch(a.hue).fg), const SizedBox(width: 6)],
          Flexible(
            child: Text(a?.name ?? 'Account', style: ts(13, 700, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 2),
          AppIcon(ms('keyboard_arrow_down'), size: 16, color: c.muted),
        ],
      ),
    );
  }
}

/// [reason] is shown while the suggested category is still the pick.
class _CategoryHint extends StatelessWidget {
  const _CategoryHint({required this.reason, required this.nothingChosen});
  final String? reason;
  final bool nothingChosen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        Text('Category', style: ts(13, 700, c.text)),
        const SizedBox(width: 8),
        if (reason case final why?) ...[
          AppIcon(ms(why.startsWith('You') ? 'history' : 'star_shine'), size: 13, color: c.link),
          const SizedBox(width: 4),
          Expanded(
            child: Text(why, style: ts(12, 600, c.link), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ] else if (nothingChosen)
          Expanded(child: Text('Pick one to add it', style: ts(12, 600, c.muted))),
      ],
    );
  }
}

/// Tapping the chosen sub-category again goes back to just the main one.
class _SubChips extends StatelessWidget {
  const _SubChips({required this.main, required this.subs, required this.chosen, required this.onPick});
  final Category main;
  final List<Category> subs;
  final String? chosen;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 10, 8, 0),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        ChoiceChipPill(label: 'Just ${main.name}', selected: chosen == main.id, onTap: () => onPick(main.id)),
        for (final sub in subs) ChoiceChipPill(label: sub.name, selected: chosen == sub.id, onTap: () => onPick(chosen == sub.id ? main.id : sub.id)),
      ],
    ),
  );
}

class _Actions extends StatelessWidget {
  const _Actions({required this.addLabel, required this.onAdd, required this.onIgnore});
  final String addLabel;
  final VoidCallback? onAdd;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: _red(c).withValues(alpha: 0.12),
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: onIgnore,
                child: SizedBox(
                  height: 48,
                  child: Center(child: Text('Ignore', style: ts(15, 700, _red(c)))),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: PillButton(label: addLabel, height: 48, onTap: onAdd),
          ),
        ],
      ),
    );
  }
}

class _EditPayment extends StatefulWidget {
  const _EditPayment({required this.label, required this.name, required this.amount});
  final String label;
  final String name;
  final double amount;

  @override
  State<_EditPayment> createState() => _EditPaymentState();
}

class _EditPaymentState extends State<_EditPayment> {
  late final _name = TextEditingController(text: widget.name);
  late final _amount = TextEditingController(text: groupDigits(plainAmount(widget.amount)));

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<KaasiStore>();
    final v = parseAmount(_amount.text);
    final ok = _name.text.trim().isNotEmpty && v != null && v > 0;
    Widget box(Widget child) => Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Center(child: child),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Edit payment', style: ts(19, 800, c.text)),
        const SizedBox(height: 4),
        Text('Fix what Kaasi read from the message.', style: ts(14, 500, c.muted)),
        const SizedBox(height: 16),
        Text(widget.label, style: ts(12, 700, c.muted)),
        const SizedBox(height: 6),
        box(
          TextField(
            controller: _name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() {}),
            style: ts(15, 600, c.text),
            decoration: InputDecoration(border: InputBorder.none, isDense: true, counterText: '', hintText: 'Shop or person', hintStyle: ts(15, 500, c.muted)),
          ),
        ),
        const SizedBox(height: 12),
        Text('Amount', style: ts(12, 700, c.muted)),
        const SizedBox(height: 6),
        box(
          TextField(
            controller: _amount,
            inputFormatters: [AmountInputFormatter()],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: ts(15, 700, c.text),
            decoration: InputDecoration(
              border: InputBorder.none,
              isDense: true,
              hintText: '0',
              hintStyle: ts(15, 700, c.muted),
              prefixText: '${store.currency.symbol} ',
              prefixStyle: ts(15, 600, c.muted),
            ),
          ),
        ),
        const SizedBox(height: 18),
        PillButton(label: 'Done', onTap: ok ? () => Navigator.of(context).pop((_name.text.trim(), parseAmount(_amount.text) ?? v)) : null),
      ],
    );
  }
}

class _CategoryBubble extends StatelessWidget {
  const _CategoryBubble({required this.category, required this.selected, required this.onTap});
  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sw = c.swatch(category.hue);
    return Semantics(
      button: true,
      selected: selected,
      label: category.name,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 66,
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: selected ? sw.fg : sw.bg,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? sw.bg : Colors.transparent, width: 3, strokeAlign: BorderSide.strokeAlignOutside),
                    ),
                    alignment: Alignment.center,
                    child: AppIcon(category.icon, size: 22, color: selected ? Colors.white : sw.fg),
                  ),
                  if (selected)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(color: c.surface, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                          alignment: Alignment.center,
                          child: AppIcon(ms('check'), size: 11, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ts(11, selected ? 800 : 600, selected ? c.text : c.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _when(DateTime at, KaasiStore store) => isToday(at) ? store.time(at) : '${dayLabel(at)}, ${store.time(at)}';

class _BubblePages extends StatefulWidget {
  const _BubblePages({required this.categories, required this.selected, required this.onTap});
  final List<Category> categories;
  final String? selected;
  final ValueChanged<Category> onTap;

  @override
  State<_BubblePages> createState() => _BubblePagesState();
}

class _BubblePagesState extends State<_BubblePages> {
  static const perRow = 4, perPage = 8;
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final cats = widget.categories;
    final pages = (cats.length / perPage).ceil();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Column(
        children: [
          SizedBox(
            height: 78 * 2 + 6,
            child: PageView.builder(
              itemCount: pages,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, p) {
                final slice = cats.skip(p * perPage).take(perPage).toList();
                return Column(
                  children: [
                    for (var r = 0; r < 2; r++) ...[
                      if (r > 0) const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = r * perRow; i < r * perRow + perRow; i++)
                            Expanded(
                              child: i < slice.length
                                  ? Center(
                                      child: _CategoryBubble(category: slice[i], selected: widget.selected == slice[i].id, onTap: () => widget.onTap(slice[i])),
                                    )
                                  : const SizedBox(),
                            ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          if (pages > 1) ...[
            const SizedBox(height: 8),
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
        ],
      ),
    );
  }
}

Color _red(KaasiColors c) => c.isDark ? const Color(0xFFFF7A7A) : const Color(0xFFC62828);

/// The categories a rule offers: pick one, or split the payment between them.
class _OfferedCategories extends StatelessWidget {
  const _OfferedCategories({
    required this.ids,
    required this.chosen,
    required this.splitting,
    required this.controllers,
    required this.typedFlags,
    required this.status,
    required this.onPick,
    required this.onSplit,
    required this.onTyped,
  });
  final List<String> ids;
  final String? chosen;
  final bool splitting;
  final List<TextEditingController> controllers;
  final List<bool> typedFlags;
  final String status;
  final void Function(String) onPick;
  final VoidCallback onSplit;
  final void Function(int, String) onTyped;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your rule offers', style: ts(12, 700, c.muted)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final id in ids) ChoiceChipPill(label: store.category(id)?.name ?? '', selected: chosen == id, onTap: () => onPick(id)),
              ChoiceChipPill(label: 'Split', selected: splitting, onTap: onSplit),
            ],
          ),
          if (splitting) ...[
            const SizedBox(height: 10),
            for (var i = 0; i < ids.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(child: Text(store.category(ids[i])?.name ?? '', style: ts(14, 600, c.text))),
                    SizedBox(
                      width: 112,
                      child: TextField(
                        controller: controllers[i],
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textAlign: TextAlign.end,
                        style: ts(14, 700, typedFlags[i] ? c.text : c.muted),
                        decoration: InputDecoration(isDense: true, prefixText: store.currency.symbol, border: const OutlineInputBorder()),
                        onChanged: (t) => onTyped(i, t),
                      ),
                    ),
                  ],
                ),
              ),
            Text(status, style: ts(12, 700, c.link)),
          ],
        ],
      ),
    );
  }
}
