import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../../data/models.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart';
import '../entry_view.dart';
import '../notifications_screen.dart';

enum WebTab { overview, transactions, analytics, accounts, goals, subscriptions, bills, lend, assets, review, settings }

class WebNav extends InheritedWidget {
  const WebNav({super.key, required super.child, required this.go, required this.search, required this.entry, required this.showCategory});

  final void Function(WebTab tab) go;

  final void Function(String query) search;

  final void Function(String categoryId, DateTime from, DateTime to) showCategory;

  final Future<void> Function({EntryKind kind, Entry? editing}) entry;

  static WebNav of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WebNav>()!;

  @override
  bool updateShouldNotify(WebNav old) => false;
}

class WebPage extends StatelessWidget {
  const WebPage({super.key, required this.title, required this.subtitle, required this.child, this.actions = const [], this.search = true});
  final String title;
  final String subtitle;
  final List<Widget> actions;
  final Widget child;
  final bool search;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final nav = WebNav.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(22, 800, c.text, spacing: -0.5)),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, 500, c.muted)),
                  ],
                ),
              ),
              if (search) ...[const SizedBox(width: 16), const _SearchBox()],
              for (final a in actions) ...[const SizedBox(width: 12), a],
              const SizedBox(width: 12),
              const NotificationBell(),
              const SizedBox(width: 12),
              WebButton(
                label: 'New entry',
                icon: 'add',
                primary: true,
                onTap: () => nav.entry(kind: EntryKind.expense),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(32, 24, 32, 32), child: child),
        ),
      ],
    );
  }
}

class _SearchBox extends StatefulWidget {
  const _SearchBox();

  @override
  State<_SearchBox> createState() => _SearchBoxState();
}

class _SearchBoxState extends State<_SearchBox> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      width: 300,
      height: 44,
      child: TextField(
        controller: _text,
        style: ts(14, 500, c.text),
        textInputAction: TextInputAction.search,
        onSubmitted: (q) {
          WebNav.of(context).search(q.trim());
          _text.clear();
        },
        decoration: webInput(context, hint: 'Search, e.g. lunch, 1500', icon: 'search'),
      ),
    );
  }
}

InputDecoration webInput(BuildContext context, {String? hint, String? icon, String? prefix, double prefixSize = 14}) {
  final c = context.c;
  OutlineInputBorder edge(Color color, [double w = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: color, width: w),
  );
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: c.surface,
    hintText: hint,
    hintStyle: ts(14, 500, c.muted),
    // An icon-slot prefix shows before anything is typed.
    prefixIcon: icon != null
        ? Padding(
            padding: const EdgeInsets.only(left: 14, right: 10),
            child: AppIcon(ms(icon), size: 18, color: c.muted),
          )
        : (prefix == null
              ? null
              : Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8),
                  child: Text(prefix, style: ts(prefixSize, 700, c.muted)),
                )),
    prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: edge(c.border),
    enabledBorder: edge(c.border),
    focusedBorder: edge(c.accent, 1.5),
  );
}

class WebCard extends StatelessWidget {
  const WebCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.color, this.border});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border ?? c.border, width: border == null ? 1 : 2),
        boxShadow: c.shadow,
      ),
      child: child,
    );
  }
}

class CardTitle extends StatelessWidget {
  const CardTitle(this.title, {super.key, this.trailing, this.link, this.onLink});
  final String title;
  final String? trailing;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        Expanded(child: Text(title, style: ts(16, 700, c.text))),
        if (trailing != null) Text(trailing!, style: ts(13, 500, c.muted)),
        if (link != null) WebLink(link!, onTap: onLink),
      ],
    );
  }
}

class WebLink extends StatelessWidget {
  const WebLink(this.label, {super.key, this.onTap});
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Text(label, style: ts(13, 700, context.c.link)),
    ),
  );
}

class WebButton extends StatelessWidget {
  const WebButton({super.key, required this.label, required this.onTap, this.icon, this.primary = false, this.danger = false, this.expand = false});
  final String label;
  final String? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final enabled = onTap != null;
    final fg = !enabled ? c.muted : (primary ? Colors.white : (danger ? c.warn : c.text));
    final bg = !enabled ? c.track : (primary ? c.accent : (danger ? c.warn.withValues(alpha: 0.10) : c.surface));
    return SizedBox(
      height: 44,
      width: expand ? double.infinity : null,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: primary || !enabled ? BorderSide.none : BorderSide(color: danger ? c.warn.withValues(alpha: 0.35) : c.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[AppIcon(ms(icon!), size: 18, color: fg), const SizedBox(width: 8)],
                Text(label, maxLines: 1, style: ts(14, 700, fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class WebTabs<T> extends StatelessWidget {
  const WebTabs({super.key, required this.options, required this.value, required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.seg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in options.entries)
            Semantics(
              selected: o.key == value,
              button: true,
              child: GestureDetector(
                onTap: () => onChanged(o.key),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: o.key == value ? c.thumb : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: o.key == value && !c.isDark ? const [BoxShadow(color: Color(0x24101228), blurRadius: 8, offset: Offset(0, 2))] : null,
                    ),
                    child: Text(o.value, style: ts(13, o.key == value ? 700 : 600, o.key == value ? c.text : c.muted)),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class WebSelect<T> extends StatelessWidget {
  const WebSelect({super.key, required this.items, required this.value, required this.onChanged, this.label, this.width});
  final Map<T, String> items;
  final T value;
  final ValueChanged<T> onChanged;
  final String? label;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final box = Container(
      width: width,
      height: 44,
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: items.containsKey(value) ? value : null,
          isExpanded: width != null,
          borderRadius: BorderRadius.circular(14),
          dropdownColor: c.surface,
          icon: AppIcon(ms('keyboard_arrow_down'), size: 20, color: c.muted),
          style: ts(14, 600, c.text),
          items: [
            for (final i in items.entries)
              DropdownMenuItem(
                value: i.key,
                child: Text(i.value, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 600, c.text)),
              ),
          ],
          onChanged: (v) => v == null ? null : onChanged(v),
        ),
      ),
    );
    if (label == null) return box;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [WebLabel(label!), const SizedBox(height: 6), box]);
  }
}

class WebLabel extends StatelessWidget {
  const WebLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: ts(12, 700, context.c.muted));
}

class WebIcon extends StatelessWidget {
  const WebIcon(this.icon, this.hue, {super.key, this.size = 34});
  final String icon;
  final Hue hue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sw = context.c.swatch(hue);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: sw.bg, borderRadius: BorderRadius.circular(size * 0.32)),
      alignment: Alignment.center,
      child: AppIcon(icon, size: size * 0.53, color: sw.fg),
    );
  }
}

class StatCard extends StatelessWidget {
  const StatCard({super.key, required this.label, required this.value, this.note, this.color});
  final String label;
  final String value;
  final String? note;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: ts(13, 500, c.muted)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: ts(26, 800, color ?? c.text, spacing: -0.8)),
          ),
          if (note != null) ...[const SizedBox(height: 6), Text(note!, style: ts(12, 500, c.muted))],
        ],
      ),
    );
  }
}

/// As many per row as fit at [minWidth], all the same width.
class WebGrid extends StatelessWidget {
  const WebGrid({super.key, required this.children, required this.minWidth, this.gap = 16, this.max, this.fill = true});
  final List<Widget> children;
  final double minWidth;
  final double gap;
  final int? max;

  /// Widen children to fill a row that is not full.
  final bool fill;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      var n = math.max(1, ((box.maxWidth + gap) / (minWidth + gap)).floor());
      if (max != null) n = math.min(n, max!);
      if (fill) n = math.min(n, math.max(1, children.length));
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += n) {
        final row = children.sublist(i, math.min(i + n, children.length));
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var j = 0; j < n; j++) ...[if (j > 0) SizedBox(width: gap), Expanded(child: j < row.length ? row[j] : const SizedBox())],
              ],
            ),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) SizedBox(height: gap), rows[i]],
        ],
      );
    },
  );
}

class WebSplit extends StatelessWidget {
  const WebSplit({super.key, required this.main, required this.side, this.flex = 2, this.breakAt = 860, this.gap = 16, this.sideFirst = false, this.equal = false});
  final Widget main;
  final Widget side;
  final int flex;
  final double breakAt;
  final double gap;

  final bool sideFirst;

  /// Not for content that sizes itself to the width, like [WebGrid].
  final bool equal;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      if (box.maxWidth < breakAt) {
        final both = sideFirst ? [side, SizedBox(height: gap), main] : [main, SizedBox(height: gap), side];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: both);
      }
      final a = Expanded(flex: flex, child: main), b = Expanded(child: side);
      final row = Row(
        crossAxisAlignment: equal ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
        children: sideFirst ? [b, SizedBox(width: gap), a] : [a, SizedBox(width: gap), b],
      );
      return equal ? IntrinsicHeight(child: row) : row;
    },
  );
}

class EntryTable extends StatelessWidget {
  const EntryTable({super.key, required this.entries, this.empty = 'No entries.'});
  final List<Entry> entries;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(child: Text(empty, style: ts(14, 500, c.muted))),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: _cells(context, const [Text('Date'), Text('Description'), Text('Category'), Text('Account'), Text('Amount', textAlign: TextAlign.right)], ts(12, 700, c.muted)),
        ),
        for (final e in entries) _Row(entry: e),
      ],
    );
  }
}

Widget _cells(BuildContext context, List<Widget> cells, TextStyle style) => DefaultTextStyle(
  style: style,
  child: Row(
    children: [
      SizedBox(width: 90, child: cells[0]),
      const SizedBox(width: 12),
      Expanded(flex: 2, child: cells[1]),
      const SizedBox(width: 12),
      Expanded(child: cells[2]),
      const SizedBox(width: 12),
      Expanded(child: cells[3]),
      const SizedBox(width: 12),
      SizedBox(
        width: 130,
        child: Align(alignment: Alignment.centerRight, child: cells[4]),
      ),
    ],
  ),
);

class _Row extends StatelessWidget {
  const _Row({required this.entry});
  final Entry entry;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final e = entry;
    final cat = store.category(e.categoryId);
    String name(String? id) => store.accounts.where((a) => a.id == id).firstOrNull?.name ?? '?';
    final tr = e.kind == EntryKind.transfer;
    final fix = e.kind == EntryKind.balanceFix;
    final isIn = e.kind == EntryKind.income;
    final icon = cat?.icon ?? ms(fix ? 'tune' : 'swap_horiz');
    final hue = cat?.hue ?? Hue.gray;
    final amount = store.hideAmounts ? '••••' : '${isIn ? '+' : (e.kind == EntryKind.expense ? '−' : '')}${store.number(e.amount)}';
    final catName = tr
        ? 'Transfer'
        : (fix
              ? 'Balance fix'
              : (e.isSplit
                    ? e.splits.map((p) => store.category(p.categoryId)?.name).whereType<String>().join(' + ')
                    : (cat == null ? '—' : (cat.isSub ? '${store.category(cat.parentId)?.name} › ${cat.name}' : cat.name))));
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => showEntryView(context, e, onEdit: () => WebNav.of(context).entry(editing: e)),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: _cells(context, [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(DateFormat(e.date.year == DateTime.now().year ? 'd MMM' : 'd MMM yy').format(e.date), style: ts(14, 600, c.text)),
                Text(store.time(e.date), style: ts(12, 500, c.muted)),
              ],
            ),
            Row(
              children: [
                WebIcon(icon, hue),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(e.title.isEmpty ? catName : e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, c.text)),
                ),
                if (e.auto) ...[const SizedBox(width: 8), _Tag('Auto')],
              ],
            ),
            Text(catName, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 500, c.muted)),
            Text(tr ? '${name(e.accountId)} → ${e.toGoalId != null ? (store.transferTarget(e) ?? '?') : name(e.toAccountId)}' : name(e.accountId), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(14, 500, c.muted)),
            Text(amount, style: ts(14, 700, isIn ? c.pos : c.text)),
          ], ts(14, 500, c.text)),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: ts(11, 700, c.link)),
    );
  }
}

(Color, Color) flowColors(BuildContext context) {
  final dark = context.c.isDark;
  return dark ? (const Color(0xFF5BE0A4), const Color(0xFF60A5FA)) : (const Color(0xFF0E9F6E), const Color(0xFF2563EB));
}

class FlowChart extends StatelessWidget {
  const FlowChart({super.key, required this.months, this.height = 210});

  /// (label, income, spent), oldest first.
  final List<(String, double, double)> months;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final (inColor, outColor) = flowColors(context);
    final top = _niceTop(months.fold<double>(0, (m, x) => math.max(m, math.max(x.$2, x.$3))));
    String tick(double v) => v >= 1000000 ? '${plainAmount(v / 1000000, decimals: 1)}M' : (v >= 1000 ? '${plainAmount(v / 1000, decimals: 1)}k' : plainAmount(v, decimals: 1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 40,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (var i = 4; i >= 0; i--) Text(store.hideAmounts && i > 0 ? '' : tick(top * i / 4), style: ts(11, 600, c.muted))],
                ),
              ),
              Expanded(
                child: Stack(
                  children: [
                    Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 0; i < 5; i++)
                          Padding(
                            padding: const EdgeInsets.only(top: 7),
                            child: Container(height: 1, color: c.border),
                          ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      // Each month gets the full height, so its bars stand on the zero line.
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final m in months)
                            Expanded(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _Bar(value: m.$2, top: top, color: inColor, tip: 'Income ${store.money(m.$2)}'),
                                  const SizedBox(width: 6),
                                  _Bar(value: m.$3, top: top, color: outColor, tip: 'Spent ${store.money(m.$3)}'),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const SizedBox(width: 40),
            for (final m in months)
              Expanded(
                child: Text(m.$1, textAlign: TextAlign.center, style: ts(12, 600, c.muted)),
              ),
          ],
        ),
      ],
    );
  }
}

/// A round number at or above [v] that splits evenly into four steps.
double _niceTop(double v) {
  if (v <= 0) return 4;
  final mag = math.pow(10, (math.log(v / 4) / math.ln10).floor()).toDouble();
  for (final step in [1, 2, 2.5, 5, 10]) {
    if (step * mag * 4 >= v) return step * mag * 4;
  }
  return mag * 40;
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.top, required this.color, required this.tip});
  final double value;
  final double top;
  final Color color;
  final String tip;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tip,
    child: FractionallySizedBox(
      heightFactor: top == 0 ? 0 : (value / top).clamp(0.0, 1.0),
      child: Container(
        width: 18,
        constraints: BoxConstraints(minHeight: value > 0 ? 3 : 0),
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
        ),
      ),
    ),
  );
}

class FlowLegend extends StatelessWidget {
  const FlowLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (inColor, outColor) = flowColors(context);
    Widget dot(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: ts(12, 600, c.muted)),
      ],
    );
    return Row(mainAxisSize: MainAxisSize.min, children: [dot(inColor, 'Income'), const SizedBox(width: 14), dot(outColor, 'Spent')]);
  }
}

List<(String, double, double)> monthsUpTo(KaasiStore store, DateTime end, {int count = 6}) => [
  for (var i = count - 1; i >= 0; i--)
    () {
      final m = DateTime(end.year, end.month - i);
      return (DateFormat('MMM').format(m), store.incomeIn(m), store.spentIn(m));
    }(),
];
