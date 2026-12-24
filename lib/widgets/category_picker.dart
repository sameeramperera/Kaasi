import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

/// "Category" with a New category button.
class CategoryHeader extends StatelessWidget {
  const CategoryHeader({super.key, required this.onNew});
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        Expanded(child: Text('Category', style: ts(15, 700, c.text))),
        TextButton.icon(
          onPressed: onNew,
          icon: AppIcon(ms('add'), size: 16, color: c.link),
          label: Text('New category', style: ts(14, 700, c.link)),
        ),
      ],
    );
  }
}

/// Main categories as icon tiles, 8 to a page.
class CategoryPages extends StatefulWidget {
  const CategoryPages({super.key, required this.categories, required this.selected, required this.onPick, this.marked});
  final List<Category> categories;
  final String? selected;
  final ValueChanged<String> onPick;

  /// Several lit at once, instead of just [selected].
  final Set<String>? marked;

  @override
  State<CategoryPages> createState() => _CategoryPagesState();
}

class _CategoryPagesState extends State<CategoryPages> {
  static const perPage = 8;
  final _pager = PageController();
  int _page = 0;

  @override
  void didUpdateWidget(CategoryPages old) {
    super.didUpdateWidget(old);
    // A new category may be on another page: show that page.
    final i = widget.categories.indexWhere((c) => c.id == widget.selected);
    if (widget.selected != old.selected && i >= 0 && i ~/ perPage != _page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pager.hasClients) _pager.animateToPage(i ~/ perPage, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
      });
    }
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final pages = (widget.categories.length / perPage).ceil();
    return Column(
      children: [
        // Height follows the screen width so narrow phones do not overflow.
        LayoutBuilder(
          builder: (context, box) {
            final tileW = (box.maxWidth - 3 * 8) / 4;
            final tileH = math.max(tileW / 0.9, 82.0);
            return SizedBox(
              height: tileH * 2 + 8 + 8,
              child: PageView.builder(
                controller: _pager,
                physics: const QuickPagePhysics(),
                itemCount: pages,
                onPageChanged: (i) => setState(() => _page = i),
                itemBuilder: (_, p) {
                  final slice = widget.categories.skip(p * perPage).take(perPage).toList();
                  return GridView.count(
                    crossAxisCount: 4,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: tileW / tileH,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      for (final cat in slice)
                        CategoryTile(category: cat, selected: widget.marked?.contains(cat.id) ?? cat.id == widget.selected, onTap: () => widget.onPick(cat.id)),
                    ],
                  );
                },
              ),
            );
          },
        ),
        if (pages > 1)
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
    );
  }
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category, required this.selected, required this.onTap});
  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.accentTint : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: selected ? c.link : c.border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTile(icon: category.icon, swatch: c.swatch(category.hue), size: 34, iconSize: 18, radius: 12),
                const SizedBox(height: 5),
                Text(
                  category.name,
                  textAlign: TextAlign.center,
                  style: ts(12, selected ? 800 : 600, selected ? c.link : c.text, height: 1.15),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Just <main>", its sub-categories and a button to add one.
class SubcategoryRow extends StatelessWidget {
  const SubcategoryRow({super.key, required this.main, required this.selected, required this.onPick, required this.onAdd, this.marked, this.showMain = true});
  final Category main;
  final String? selected;
  final ValueChanged<String> onPick;
  final VoidCallback onAdd;
  final Set<String>? marked;

  /// False hides the "Just <main>" pill when there are sub-categories.
  final bool showMain;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final subs = context.watch<KaasiStore>().subcategoriesOf(main.id);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (showMain || subs.isEmpty)
            ChoiceChipPill(
              label: subs.isEmpty ? main.name : 'Just ${main.name}',
              selected: marked?.contains(main.id) ?? selected == main.id,
              onTap: () => onPick(main.id),
            ),
          for (final s in subs) ChoiceChipPill(label: s.name, selected: marked?.contains(s.id) ?? selected == s.id, onTap: () => onPick(s.id)),
          Material(
            color: Colors.transparent,
            shape: StadiumBorder(side: BorderSide(color: c.link.withValues(alpha: 0.5), width: 1.2)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onAdd,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(ms('add'), size: 15, color: c.link),
                    const SizedBox(width: 4),
                    Text('Sub-category', style: ts(13, 700, c.link)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A short flick changes page; Flutter's default needs a long drag.
class QuickPagePhysics extends PageScrollPhysics {
  const QuickPagePhysics({super.parent});

  @override
  QuickPagePhysics applyTo(ScrollPhysics? ancestor) => QuickPagePhysics(parent: buildParent(ancestor));

  @override
  double get minFlingVelocity => 30; // Flutter default: 50 px/s

  @override
  double get minFlingDistance => 6; // Flutter default: 18 px

  @override
  double? get dragStartDistanceMotionThreshold => 2;

  @override
  SpringDescription get spring => const SpringDescription(mass: 0.5, stiffness: 160, damping: 18);
}
