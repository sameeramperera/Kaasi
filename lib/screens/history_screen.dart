import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kasi_store.dart';
import '../data/history_filter.dart';
import '../data/models.dart';
import '../theme/kasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import 'home_screen.dart' show EntryRow;

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.focusSearch = false});

  final bool focusSearch;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

const _kindLabels = {EntryKind.expense: 'Expenses', EntryKind.income: 'Income', EntryKind.transfer: 'Transfers', EntryKind.balanceFix: 'Balance fixes'};

class _HistoryScreenState extends State<HistoryScreen> {
  final _query = TextEditingController();
  HistoryFilter _filter = const HistoryFilter();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// Newest first.
  List<Entry> _apply(KasiStore store, HistoryFilter f) {
    final q = _query.text.trim();
    final now = DateTime.now();
    String? parentOf(String id) => store.category(id)?.parentId;
    return store.entries.where((e) => f.matches(e, parentOf, now) && store.matchesSearch(e, q)).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final picked = await showKasiSheet<HistoryPeriod>(context, (ctx) {
      final c = ctx.c;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Period', style: ts(22, 800, c.text, spacing: -0.5)),
          const SizedBox(height: 4),
          Text('Show entries from', style: ts(13, 500, c.muted)),
          const SizedBox(height: 16),
          _TileGrid(
            columns: 2,
            children: [
              for (final p in HistoryPeriod.values)
                _PeriodTile(
                  label: p == HistoryPeriod.custom ? 'Pick days' : HistoryFilter(period: p).periodLabel(now),
                  detail: p == HistoryPeriod.custom ? (_filter.period == p ? _filter.periodLabel(now) : 'Any range') : _rangeHint(p, now),
                  icon: p == HistoryPeriod.custom ? 'calendar_today' : null,
                  selected: _filter.period == p,
                  onTap: () => Navigator.of(ctx).pop(p),
                ),
            ],
          ),
        ],
      );
    });
    if (picked == null || !mounted) return;
    if (picked != HistoryPeriod.custom) return setState(() => _filter = _filter.copyWith(period: picked));
    final last = DateTime(now.year + 5, 12, 31);
    final from = await showKasiDatePicker(context, title: 'From', initial: _filter.from ?? DateTime(now.year, now.month), last: last);
    if (from == null || !mounted) return;
    final to = await showKasiDatePicker(
      context,
      title: 'To',
      initial: (_filter.to != null && !_filter.to!.isBefore(from)) ? _filter.to! : (now.isBefore(from) ? from : now),
      last: last,
    );
    if (to == null || !mounted) return;
    final (a, b) = to.isBefore(from) ? (to, from) : (from, to);
    setState(() => _filter = _filter.copyWith(period: HistoryPeriod.custom, from: a, to: b));
  }

  Future<void> _pickKinds(KasiStore store) async {
    final base = _apply(store, _filter.copyWith(kinds: {}));
    const look = {
      EntryKind.expense: ('north_east', Hue.orange),
      EntryKind.income: ('south_west', Hue.green),
      EntryKind.transfer: ('swap_horiz', Hue.blue),
      EntryKind.balanceFix: ('tune', Hue.gray),
    };
    final picked = await _pickMany(
      context,
      title: 'Type',
      selected: {for (final k in _filter.kinds) k.name},
      preview: (ids) => ids.isEmpty ? base.length : base.where((e) => ids.contains(e.kind.name)).length,
      options: [
        for (final k in EntryKind.values)
          if (k != EntryKind.balanceFix || base.any((e) => e.kind == k))
            _Option(k.name, _kindLabels[k]!, icon: ms(look[k]!.$1), hue: look[k]!.$2, count: base.where((e) => e.kind == k).length),
      ],
    );
    if (picked == null) return;
    setState(
      () => _filter = _filter.copyWith(
        kinds: {
          for (final k in EntryKind.values)
            if (picked.contains(k.name)) k,
        },
      ),
    );
  }

  Future<void> _pickCategories(KasiStore store) async {
    final base = _apply(store, _filter.copyWith(categoryIds: {}));
    final used = <String, int>{};
    for (final e in base) {
      final id = e.categoryId;
      if (id == null) continue;
      used[id] = (used[id] ?? 0) + 1;
      final parent = store.category(id)?.parentId;
      if (parent != null) used[parent] = (used[parent] ?? 0) + 1;
    }
    final options = <_Option>[];
    for (final income in [false, true]) {
      final mains = [...store.categoriesFor(income: income), ...store.archivedCategories.where((c) => !c.isSub && c.isIncome == income && used.containsKey(c.id))];
      options.add(_Option.header(income ? 'Income' : 'Expenses'));
      for (final m in mains) {
        options.add(_Option(m.id, m.name, icon: m.icon, hue: m.hue, count: used[m.id] ?? 0));
        for (final s in store.subcategoriesOf(m.id, archived: true).where((s) => !s.archived || used.containsKey(s.id))) {
          options.add(_Option(s.id, s.name, icon: s.icon, hue: s.hue, count: used[s.id] ?? 0, parent: m.name, parentId: m.id));
        }
      }
    }
    String? parentOf(String id) => store.category(id)?.parentId;
    final picked = await _pickMany(
      context,
      title: 'Category',
      note: 'Picking a main category also shows its sub-categories.',
      selected: _filter.categoryIds,
      options: options,
      preview: (ids) => ids.isEmpty ? base.length : base.where((e) => e.categoryId != null && (ids.contains(e.categoryId) || ids.contains(parentOf(e.categoryId!)))).length,
    );
    if (picked != null) setState(() => _filter = _filter.copyWith(categoryIds: picked));
  }

  Future<void> _pickAccounts(KasiStore store) async {
    final base = _apply(store, _filter.copyWith(accountIds: {}));
    int count(String id) => base.where((e) => e.accountId == id || e.toAccountId == id).length;
    final picked = await _pickMany(
      context,
      title: 'Account',
      selected: _filter.accountIds,
      preview: (ids) => ids.isEmpty ? base.length : base.where((e) => ids.contains(e.accountId) || ids.contains(e.toAccountId)).length,
      options: [
        for (final a in store.accounts)
          if (!a.archived || count(a.id) > 0) _Option(a.id, a.name, icon: a.icon, hue: a.hue, count: count(a.id)),
      ],
    );
    if (picked != null) setState(() => _filter = _filter.copyWith(accountIds: picked));
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final q = _query.text.trim();
    final now = DateTime.now();
    final list = _apply(store, _filter);
    final f = _filter;

    // Flattened for a lazy list.
    final items = <Object>[];
    final days = <DateTime, List<Entry>>{};
    final months = <DateTime, _Totals>{};
    for (final e in list) {
      final d = DateTime(e.date.year, e.date.month, e.date.day);
      final m = DateTime(d.year, d.month);
      if (!months.containsKey(m)) {
        months[m] = _Totals();
        items.add(_Month(m));
      }
      months[m]!.add(e);
      if (!days.containsKey(d)) items.add(d);
      days.putIfAbsent(d, () => []).add(e);
    }
    final total = _Totals()..addAll(list);

    final today = DateTime(now.year, now.month, now.day);
    String dayLabel(DateTime d) {
      if (d == today) return 'Today';
      if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
      return DateFormat('EEEE, d MMMM').format(d);
    }

    String many(Set<String> ids, String noun, String Function(String) name) => ids.isEmpty ? noun : (ids.length == 1 ? name(ids.first) : '${ids.length} ${noun.toLowerCase()}s');
    final accountName = {for (final a in store.accounts) a.id: a.name};

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                children: [
                  RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                  const SizedBox(width: 12),
                  Text('History', style: ts(26, 800, c.text, spacing: -0.6)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    AppIcon(ms('search'), size: 20, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _query,
                        autofocus: widget.focusSearch,
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        style: ts(15, 500, c.text),
                        decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Search, e.g. lunch, 1500', hintStyle: ts(15, 500, c.muted)),
                      ),
                    ),
                    if (q.isNotEmpty)
                      Semantics(
                        button: true,
                        label: 'Clear search',
                        child: GestureDetector(
                          onTap: () => setState(_query.clear),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: AppIcon(ms('close'), size: 18, color: c.muted),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 54,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
                children: [
                  if (f.activeCount > 0) _ClearChip(onTap: () => setState(() => _filter = const HistoryFilter())),
                  _DropChip(icon: ms('calendar_today'), label: f.periodLabel(now), active: f.period != HistoryPeriod.all, onTap: _pickPeriod),
                  _DropChip(
                    label: many({for (final k in f.kinds) k.name}, 'Type', (n) => _kindLabels[EntryKind.values.byName(n)]!),
                    active: f.kinds.isNotEmpty,
                    onTap: () => _pickKinds(store),
                  ),
                  _DropChip(label: many(f.categoryIds, 'Category', (id) => store.category(id)?.name ?? '?'), active: f.categoryIds.isNotEmpty, onTap: () => _pickCategories(store)),
                  _DropChip(label: many(f.accountIds, 'Account', (id) => accountName[id] ?? '?'), active: f.accountIds.isNotEmpty, onTap: () => _pickAccounts(store)),
                ],
              ),
            ),
            if (list.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                child: _Summary(count: list.length, totals: total, label: f.periodLabel(now)),
              ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          store.entries.isEmpty
                              ? 'No entries yet. Tap + on Home to add one.'
                              : 'Nothing matches${q.isEmpty ? '' : ' "$q"'}${f.activeCount > 0 ? ' with these filters' : ''}.',
                          textAlign: TextAlign.center,
                          style: ts(14, 500, c.muted),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final item = items[i];
                        if (item is _Month) {
                          final m = item.start;
                          return _GroupHeader(label: DateFormat(m.year == now.year ? 'MMMM' : 'MMMM yyyy').format(m), totals: months[m]!, big: true);
                        }
                        final key = item as DateTime;
                        final group = days[key]!;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _GroupHeader(label: dayLabel(key), totals: _Totals()..addAll(group)),
                            KasiCard(
                              padding: EdgeInsets.zero,
                              radius: 24,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4),
                                  child: Column(children: [for (final e in group) EntryRow(entry: e)]),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Month {
  const _Month(this.start);
  final DateTime start;
}

/// Transfers and balance fixes count in neither.
class _Totals {
  double inn = 0, out = 0;
  void add(Entry e) {
    if (e.kind == EntryKind.income) inn += e.amount;
    if (e.kind == EntryKind.expense) out += e.amount;
  }

  void addAll(Iterable<Entry> es) => es.forEach(add);
}

class _Summary extends StatelessWidget {
  const _Summary({required this.count, required this.totals, required this.label});
  final int count;
  final _Totals totals;
  final String label;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final dark = c.isDark;
    final hidden = store.hideAmounts;
    final text = dark ? Colors.white : c.text;
    final muted = dark ? Colors.white.withValues(alpha: 0.72) : c.muted;
    final net = totals.inn - totals.out;
    Widget flow(String icon, Color color, String name, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 14, color: color),
              const SizedBox(width: 6),
              Text(name, style: ts(12, 600, muted)),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: ts(16, 700, text)),
          ),
        ],
      ),
    );
    return GlowCard(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Net · $label', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, 600, muted)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: dark ? Colors.white.withValues(alpha: 0.10) : const Color(0x0D141428), borderRadius: BorderRadius.circular(999)),
                  child: Text('$count ${count == 1 ? 'entry' : 'entries'}', style: ts(12, 700, text)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(store.currency.symbol, style: ts(18, 700, text.withValues(alpha: 0.7))),
                  const SizedBox(width: 6),
                  Text(hidden ? '••••••' : '${net < 0 ? '−' : '+'}${store.number(net.abs(), cents: false)}', style: ts(32, 800, text, spacing: -1)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(height: 1, color: dark ? Colors.white.withValues(alpha: 0.10) : const Color(0x14141428)),
            const SizedBox(height: 14),
            Row(
              children: [
                flow(ms('south_west'), dark ? const Color(0xFF5BE0A4) : c.pos, 'In', hidden ? '••••' : '+${store.number(totals.inn, cents: false)}'),
                const SizedBox(width: 12),
                flow(ms('north_east'), dark ? const Color(0xFFFFAE73) : c.warn, 'Out', hidden ? '••••' : '−${store.number(totals.out, cents: false)}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label, required this.totals, this.big = false});
  final String label;
  final _Totals totals;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final show = !store.hideAmounts;
    if (big) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 4, 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // The name keeps its width; the sums shrink if huge.
            Text(label, maxLines: 1, style: ts(20, 800, c.text, spacing: -0.4)),
            const SizedBox(width: 12),
            if (show && (totals.inn > 0 || totals.out > 0))
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    children: [
                      if (totals.inn > 0) _Amount('+${store.number(totals.inn, cents: false)}', fg: c.pos, bg: c.posTint),
                      if (totals.inn > 0 && totals.out > 0) const SizedBox(width: 6),
                      if (totals.out > 0) _Amount('−${store.number(totals.out, cents: false)}', fg: c.text, bg: c.surface),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 16, 6, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(label.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, 700, c.muted, spacing: 0.7)),
          ),
          if (show && totals.inn > 0) Text('+${store.number(totals.inn)}', style: ts(12, 700, c.pos)),
          if (show && totals.inn > 0 && totals.out > 0) const SizedBox(width: 8),
          if (show && totals.out > 0) Text('−${store.number(totals.out)}', style: ts(12, 700, c.muted)),
        ],
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount(this.text, {required this.fg, required this.bg});
  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
    child: Text(text, maxLines: 1, style: ts(12, 700, fg)),
  );
}

class _DropChip extends StatelessWidget {
  const _DropChip({required this.label, required this.active, required this.onTap, this.icon});
  final String label;
  final bool active;
  final VoidCallback onTap;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = active ? Colors.white : c.text;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? c.accent : c.surface,
        shape: StadiumBorder(side: BorderSide(color: active ? c.accent : c.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[AppIcon(icon!, size: 15, color: active ? fg : c.muted), const SizedBox(width: 6)],
                Text(label, style: ts(13, active ? 700 : 600, fg)),
                const SizedBox(width: 2),
                AppIcon(ms('keyboard_arrow_down'), size: 18, color: active ? fg : c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ClearChip extends StatelessWidget {
  const _ClearChip({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: c.warn.withValues(alpha: 0.12),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(ms('close'), size: 15, color: c.warn),
                const SizedBox(width: 4),
                Text('Clear', style: ts(13, 700, c.warn)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Option {
  const _Option(String this.id, this.label, {this.icon, this.hue, this.count = 0, this.parent, this.parentId});
  const _Option.header(this.label) : id = null, icon = null, hue = null, count = 0, parent = null, parentId = null;
  final String? id;
  final String label;
  final String? icon;
  final Hue? hue;

  final int count;

  final String? parent;
  final String? parentId;
}

Future<Set<String>?> _pickMany(
  BuildContext context, {
  required String title,
  required List<_Option> options,
  required Set<String> selected,
  required int Function(Set<String> ids) preview,
  String? note,
}) {
  final picked = {...selected};
  final sections = <(String?, List<_Option>)>[];
  for (final o in options) {
    if (o.id == null || sections.isEmpty) sections.add((o.id == null ? o.label : null, []));
    if (o.id != null) sections.last.$2.add(o);
  }
  return showKasiSheet<Set<String>>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final c = ctx.c;
        void flip(String id) => setSheet(() => picked.contains(id) ? picked.remove(id) : picked.add(id));
        final n = preview(picked);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: ts(22, 800, c.text, spacing: -0.5)),
                      const SizedBox(height: 4),
                      Text(picked.isEmpty ? (note ?? 'Pick one or more') : '${picked.length} picked', style: ts(13, 500, c.muted)),
                    ],
                  ),
                ),
                if (picked.isNotEmpty)
                  Material(
                    color: c.surface2,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => setSheet(picked.clear),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Text('Clear', style: ts(13, 700, c.text)),
                      ),
                    ),
                  ),
              ],
            ),
            for (final (heading, items) in sections) ...[
              const SizedBox(height: 18),
              if (heading != null) ...[Text(heading.toUpperCase(), style: ts(11, 800, c.muted, spacing: 0.8)), const SizedBox(height: 10)],
              _TileGrid(
                columns: 3,
                children: [for (final o in items.where((o) => o.parent == null)) _OptionTile(option: o, selected: picked.contains(o.id), onTap: () => flip(o.id!))],
              ),
              for (final parent in {
                for (final o in items)
                  if (o.parent != null && (picked.contains(o.parentId) || items.any((x) => x.parentId == o.parentId && picked.contains(x.id)))) o.parent!,
              }) ...[
                const SizedBox(height: 14),
                Text('$parent: more exact', style: ts(12, 700, c.muted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final o in items.where((o) => o.parent == parent)) _OptionChip(option: o, selected: picked.contains(o.id), onTap: () => flip(o.id!))],
                ),
              ],
            ],
            const SizedBox(height: 22),
            PillButton(label: n == 0 ? 'Nothing to show' : 'Show $n ${n == 1 ? 'entry' : 'entries'}', onTap: () => Navigator.of(ctx).pop(picked)),
          ],
        );
      },
    ),
  );
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.columns, required this.children});
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      const gap = 10.0;
      final w = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    },
  );
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.option, required this.selected, required this.onTap});
  final _Option option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final o = option;
    final sw = c.swatch(o.hue ?? Hue.gray);
    return Semantics(
      selected: selected,
      button: true,
      label: '${o.label}, ${o.count} ${o.count == 1 ? 'entry' : 'entries'}',
      excludeSemantics: true,
      child: Opacity(
        opacity: o.count == 0 && !selected ? 0.5 : 1,
        child: Material(
          color: selected ? c.accentTint : c.surface2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: selected ? c.accent : Colors.transparent, width: 2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(color: selected ? c.surface : sw.bg, borderRadius: BorderRadius.circular(13)),
                          alignment: Alignment.center,
                          child: o.icon == null ? null : AppIcon(o.icon!, size: 20, color: sw.fg),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: ts(13, 700, c.text)),
                      const SizedBox(height: 2),
                      Text(o.count == 0 ? 'None' : '${o.count} ${o.count == 1 ? 'entry' : 'entries'}', textAlign: TextAlign.center, style: ts(11, 600, c.muted)),
                    ],
                  ),
                ),
                if (selected)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: AppIcon(ms('check'), size: 14, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({required this.option, required this.selected, required this.onTap});
  final _Option option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final o = option;
    final fg = selected ? Colors.white : c.text;
    return Semantics(
      selected: selected,
      button: true,
      child: Opacity(
        opacity: o.count == 0 && !selected ? 0.5 : 1,
        child: Material(
          color: selected ? c.accent : c.surface2,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (o.icon != null) ...[AppIcon(o.icon!, size: 16, color: selected ? Colors.white : c.swatch(o.hue ?? Hue.gray).fg), const SizedBox(width: 6)],
                  Text(o.label, style: ts(13, 700, fg)),
                  const SizedBox(width: 6),
                  Text('${o.count}', style: ts(12, 600, selected ? Colors.white.withValues(alpha: 0.8) : c.muted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PeriodTile extends StatelessWidget {
  const _PeriodTile({required this.label, required this.detail, required this.selected, required this.onTap, this.icon});
  final String label;
  final String detail;
  final bool selected;
  final VoidCallback onTap;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.accent : c.surface2,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, selected ? Colors.white : c.text)),
                      const SizedBox(height: 2),
                      Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, selected ? Colors.white.withValues(alpha: 0.8) : c.muted)),
                    ],
                  ),
                ),
                if (icon != null) AppIcon(ms(icon!), size: 18, color: selected ? Colors.white : c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _rangeHint(HistoryPeriod p, DateTime now) {
  final r = HistoryFilter(period: p).range(now);
  if (r == null) return 'Everything';
  return HistoryFilter.rangeLabel(r.$1, r.$2.subtract(const Duration(days: 1)), now);
}
