import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kasi_store.dart';
import '../data/models.dart';
import '../data/notice_parser.dart';
import '../theme/kasi_theme.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart' show showAccountPicker;
import 'shell.dart';

class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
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
            child: Text(n == 0 ? 'Nothing to check right now.' : '$n ${n == 1 ? 'payment' : 'payments'} found. Check them, then add.', style: ts(14, 500, c.muted)),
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
                child: _DetectionCard(d: d),
              ),
        ],
      ),
    );
  }
}

class _DetectionCard extends StatefulWidget {
  const _DetectionCard({required this.d});
  final Detection d;

  @override
  State<_DetectionCard> createState() => _DetectionCardState();
}

class _DetectionCardState extends State<_DetectionCard> {
  String? _pick;
  bool _none = false;
  bool? _income;
  // Money between own accounts. On when the message says so.
  late bool _transfer = RegExp(r'own account|self[- ]?transfer|between (your |own )?accounts|to your (own|savings) account', caseSensitive: false).hasMatch(widget.d.text);
  String? _other;
  late final _fee = TextEditingController(text: groupDigits(_plain(feeIn(widget.d.text))));
  late bool _feeOn = feeIn(widget.d.text) != null;

  static String _plain(double? v) => v == null ? '' : (v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2));

  @override
  void dispose() {
    _fee.dispose();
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
    final out = await showKasiSheet<(String, double)>(context, (_) => _EditPayment(label: label, name: _merchant, amount: _value));
    if (out != null && mounted) {
      setState(() {
        _name = out.$1;
        _amount = out.$2;
      });
    }
  }

  void _more(KasiStore store, Detection d) {
    showKasiSheet(context, (ctx) {
      final c = ctx.c;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(d.source, style: ts(19, 800, c.text)),
          const SizedBox(height: 6),
          Text("If ${d.source} isn't a bank, card or wallet app, Kasi can stop reading its notifications.", style: ts(14, 500, c.muted, height: 1.4)),
          const SizedBox(height: 16),
          PillButton(
            label: "Don't read ${d.source}",
            primary: false,
            onTap: () {
              Navigator.of(ctx).pop();
              store.muteApp(d.source);
              showToast(context, "Kasi won't read ${d.source} again. Undo in Settings.");
            },
          ),
        ],
      );
    });
  }

  double get _feeValue => _feeOn ? (parseAmount(_fee.text) ?? 0) : 0;

  Widget _chargeRow(KasiColors c, KasiStore store, bool income) {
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
        : (_transfer || !income ? 'You pay ${store.money(a + f)} in total.' : (f >= a ? 'The charge is more than the amount.' : 'You keep ${store.money(a - f)}.'));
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

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final d = widget.d;
    final income = _income ?? d.isIncome;
    // A guess for the other direction doesn't apply after a flip.
    final suggested = income == d.isIncome ? store.category(d.suggestedCategoryId) : null;
    final chosen = _none ? null : (_pick ?? suggested?.id);
    final chosenMain = store.mainCategory(chosen);
    final subs = chosenMain == null ? const <Category>[] : store.subcategoriesOf(chosenMain.id);
    final cats = [?suggested, ...store.categoriesFor(income: income).where((x) => x.id != suggested?.id)];
    final accountId = _account ?? d.accountId;
    final picked = store.category(chosen);
    final sw = c.swatch(picked?.hue ?? (income ? Hue.green : Hue.gray));

    Widget pill({required Widget child, required VoidCallback onTap, bool on = false}) => Material(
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

    // The message's account is where money left, or arrived for a "credited" message.
    final others = store.moneyAccounts.where((a) => a.id != accountId).toList();
    final otherId = _other ?? (others.isEmpty ? accountId : others.first.id);
    final fromId = d.isIncome ? otherId : accountId, toId = d.isIncome ? accountId : otherId;

    Widget accountPill(String id, String title, void Function(String) onPick) {
      final a = store.accounts.where((x) => x.id == id).firstOrNull;
      return pill(
        onTap: () async {
          final picked = await showAccountPicker(context, title: title, current: id);
          if (picked != null) setState(() => onPick(picked));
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

    Widget transferPill() {
      final col = _transfer ? c.link : c.muted;
      return pill(
        on: _transfer,
        onTap: () => setState(() => _transfer = true),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(ms('swap_horiz'), size: 14, color: col),
            const SizedBox(width: 4),
            Flexible(
              child: Text('Transfer', style: ts(13, 700, col), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    }

    Widget direction(bool inn) {
      final on = !_transfer && income == inn;
      final col = on ? (inn ? c.pos : c.link) : c.muted;
      return pill(
        on: on,
        onTap: () => setState(() {
          _transfer = false;
          _income = inn;
          if (inn != income) {
            _pick = null;
            _none = false;
          }
        }),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(ms(inn ? 'south_west' : 'north_east'), size: 14, color: col),
            const SizedBox(width: 4),
            Flexible(
              child: Text(inn ? 'In' : 'Out', style: ts(13, 700, col), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    }

    return KasiCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
      radius: 28,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: sw.bg, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: AppIcon(_transfer ? ms('swap_horiz') : (picked?.icon ?? ms(income ? 'south_west' : 'north_east')), size: 22, color: _transfer ? c.link : sw.fg),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _edit(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_merchant, style: ts(16, 800, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      Text('${d.source} · ${_when(d.at, store)}', style: ts(12, 500, c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ),
              IconButton(
                onPressed: () => _edit(),
                tooltip: 'Edit name and amount',
                icon: AppIcon(ms('edit'), size: 20, color: c.muted),
              ),
              IconButton(
                onPressed: () => _more(store, d),
                tooltip: 'More',
                icon: AppIcon(ms('more_horiz'), size: 22, color: c.muted),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                GestureDetector(
                  onTap: () => _edit(),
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
                    Expanded(child: transferPill()),
                  ],
                ),
                if (!_transfer) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(income ? 'Received into' : 'Paid from', style: ts(13, 600, c.muted)),
                      const SizedBox(width: 8),
                      Flexible(child: accountPill(accountId, income ? 'Received into' : 'Paid from', (id) => _account = id)),
                    ],
                  ),
                ],
                if (_transfer) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Flexible(child: accountPill(fromId, 'Move from', (id) => d.isIncome ? _other = id : _account = id)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: AppIcon(ms('arrow_forward'), size: 18, color: c.muted),
                      ),
                      Flexible(child: accountPill(toId, 'Move to', (id) => d.isIncome ? _account = id : _other = id)),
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
                  Row(
                    children: [
                      Text('Category', style: ts(13, 700, c.text)),
                      const SizedBox(width: 8),
                      if (suggested != null && _pick == null && !_none) ...[
                        AppIcon(ms(d.reason?.startsWith('You') == true ? 'history' : 'star_shine'), size: 13, color: c.link),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(d.reason ?? 'Suggested', style: ts(12, 600, c.link), maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ] else if (chosen == null)
                        Expanded(child: Text('Pick one to add it', style: ts(12, 600, c.muted))),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
          ),
          if (!_transfer)
            _BubblePages(
              categories: cats,
              selected: chosenMain?.id,
              onTap: (cat) => setState(() {
                if (chosenMain?.id == cat.id) {
                  _none = true;
                  _pick = null;
                } else {
                  _none = false;
                  _pick = cat.id;
                }
              }),
            ),
          if (subs.isNotEmpty && !_transfer)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 8, 0),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChipPill(label: 'Just ${chosenMain!.name}', selected: chosen == chosenMain.id, onTap: () => setState(() => _pick = chosenMain.id)),
                  for (final sub in subs)
                    ChoiceChipPill(label: sub.name, selected: chosen == sub.id, onTap: () => setState(() => _pick = chosen == sub.id ? chosenMain.id : sub.id)),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                Expanded(
                  child: Material(
                    color: _red(c).withValues(alpha: 0.12),
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => store.ignoreDetection(d),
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
                  child: PillButton(
                    label: _transfer ? 'Add transfer' : (income ? 'Add income' : 'Add expense'),
                    height: 48,
                    onTap: _transfer
                        ? (fromId == toId
                              ? null
                              : () {
                                  store.acceptTransfer(d, fromId: fromId, toId: toId, fee: _feeValue, amount: _value);
                                  showToast(context, 'Transfer added.');
                                })
                        : chosen == null
                        ? null
                        : () {
                            store.acceptDetection(d, categoryId: chosen, accountId: accountId, isIncome: income, fee: _feeValue, title: _merchant, amount: _value);
                            showToast(context, '$_merchant added.');
                          },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pops the fixed name and amount.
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
  late final _amount = TextEditingController(text: groupDigits(_DetectionCardState._plain(widget.amount)));

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<KasiStore>();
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
        Text('Fix what Kasi read from the message.', style: ts(14, 500, c.muted)),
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
              Text(category.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, selected ? 800 : 600, selected ? c.text : c.muted)),
            ],
          ),
        ),
      ),
    );
  }
}

String _when(DateTime at, KasiStore store) {
  final now = DateTime.now();
  final day = DateTime(at.year, at.month, at.day), today = DateTime(now.year, now.month, now.day);
  final t = store.time(at);
  if (day == today) return t;
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday, $t';
  return '${DateFormat('d MMM').format(at)}, $t';
}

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

Color _red(KasiColors c) => c.isDark ? const Color(0xFFFF7A7A) : const Color(0xFFC62828);
