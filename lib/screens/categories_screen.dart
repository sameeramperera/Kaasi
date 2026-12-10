import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'new_category_sheet.dart';

class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  bool _income = false;

  final _open = <String>{};

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final mains = store.categoriesFor(income: _income);
    final archived = store.archivedCategories.where((x) => x.isIncome == _income).toList();

    Widget row(Category cat, {bool sub = false, VoidCallback? onTap, String? trailing}) => Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap ?? () => showEditCategorySheet(context, cat),
        child: Padding(
          padding: EdgeInsets.fromLTRB(sub ? 34 : 14, sub ? 8 : 12, 12, sub ? 8 : 12),
          child: Row(
            children: [
              IconTile(icon: cat.icon, swatch: c.swatch(cat.hue), size: sub ? 32 : 40, iconSize: sub ? 16 : 20, radius: sub ? 10 : 13),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  cat.isSub && trailing != null ? '${store.category(cat.parentId)?.name} › ${cat.name}' : cat.name,
                  style: ts(sub ? 14 : 15, sub ? 600 : 700, c.text),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (trailing != null) Text(trailing, style: ts(13, 700, c.link)) else AppIcon(ms('chevron_right'), size: 16, color: c.muted),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(child: Text('Categories', style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(
                  icon: ms('add'),
                  label: 'New category',
                  onTap: () => showNewCategorySheet(context, income: _income),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Segmented<bool>(options: const {false: 'Expenses', true: 'Income'}, value: _income, height: 40, onChanged: (v) => setState(() => _income = v)),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Text(
                'Tap a category to see its sub-categories. The pencil renames it, changes its look, archives it, or deletes it if no entries use it.',
                style: ts(13, 500, c.muted, height: 1.35),
              ),
            ),
            for (final m in mains) ...[
              const SizedBox(height: 8),
              _Folder(
                main: m,
                subs: store.subcategoriesOf(m.id),
                open: _open.contains(m.id),
                onToggle: () => setState(() => _open.contains(m.id) ? _open.remove(m.id) : _open.add(m.id)),
                row: (s) => row(s, sub: true),
                onAdd: () => showNewCategorySheet(context, income: _income, parent: m),
              ),
            ],
            if (archived.isNotEmpty) ...[
              const SizedBox(height: 20),
              const SectionLabel('Archived'),
              const SizedBox(height: 10),
              Opacity(
                opacity: 0.7,
                child: KaasiCard(
                  padding: EdgeInsets.zero,
                  radius: 22,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Column(
                      children: [
                        for (final a in archived)
                          row(
                            a,
                            trailing: 'Unarchive',
                            onTap: () {
                              store.setCategoryArchived(a.id, false);
                              showToast(context, '${a.name} is back.');
                            },
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Folder extends StatelessWidget {
  const _Folder({required this.main, required this.subs, required this.open, required this.onToggle, required this.row, required this.onAdd});
  final Category main;
  final List<Category> subs;
  final bool open;
  final VoidCallback onToggle;
  final Widget Function(Category sub) row;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = main;
    return KaasiCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            children: [
              Semantics(
                button: true,
                expanded: open,
                child: InkWell(
                  onTap: onToggle,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                    child: Row(
                      children: [
                        IconTile(icon: m.icon, swatch: c.swatch(m.hue), size: 40, iconSize: 20, radius: 13),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                              Text(subs.isEmpty ? 'No sub-categories' : (subs.length == 1 ? '1 sub-category' : '${subs.length} sub-categories'), style: ts(12, 500, c.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit ${m.name}',
                          onPressed: () => showEditCategorySheet(context, m),
                          icon: AppIcon(ms('edit_note'), size: 20, color: c.muted),
                        ),
                        AnimatedRotation(
                          turns: open ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: AppIcon(ms('keyboard_arrow_down'), size: 22, color: c.muted),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: !open
                    ? const SizedBox(width: double.infinity)
                    : Column(
                        children: [
                          Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 14), color: c.border),
                          const SizedBox(height: 4),
                          for (final s in subs) row(s),
                          InkWell(
                            onTap: onAdd,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(34, 10, 12, 12),
                              child: Row(
                                children: [
                                  AppIcon(ms('add'), size: 16, color: c.link),
                                  const SizedBox(width: 8),
                                  Text('Sub-category', style: ts(13, 700, c.link)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
