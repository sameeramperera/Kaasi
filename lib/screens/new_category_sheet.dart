import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/icon_catalog.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/own_icon_sheet.dart';

Future<Category?> showNewCategorySheet(BuildContext context, {required bool income, Category? parent}) =>
    showKaasiSheet<Category>(context, (_) => _NewCategory(income: income, parent: parent));

Future<void> showEditCategorySheet(BuildContext context, Category category) {
  final store = context.read<KaasiStore>();
  return showKaasiSheet<Category>(context, (_) => _NewCategory(income: category.isIncome, parent: category.isSub ? store.category(category.parentId) : null, editing: category));
}

class _NewCategory extends StatefulWidget {
  const _NewCategory({required this.income, this.parent, this.editing});
  final bool income;
  final Category? parent;
  final Category? editing;

  @override
  State<_NewCategory> createState() => _NewCategoryState();
}

class _NewCategoryState extends State<_NewCategory> {
  final _name = TextEditingController();

  /// A symbol name, `emoji:…` or `img:…` (see [iconKey]).
  late String _icon = (widget.editing ?? widget.parent) == null ? 'category' : iconKey((widget.editing ?? widget.parent)!.icon);
  late Hue _hue = widget.editing?.hue ?? widget.parent?.hue ?? Hue.blue;

  late Hue? _custom = _hue.isCustom ? _hue : null;
  late bool _iconChosen = widget.editing != null; // Stop suggesting once the user picks an icon.
  bool _tried = false; // Show name problems only after the first Create tap.

  @override
  void initState() {
    super.initState();
    _name.text = widget.editing?.name ?? '';
    _name.addListener(_suggest);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _suggest() {
    if (_iconChosen) return setState(() {});
    final words = _name.text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.length >= 3);
    String? hit;
    for (final w in words) {
      for (final i in iconCatalog) {
        if (i.name.replaceAll('_', ' ').contains(w) || i.tags.split(' ').any((t) => t.startsWith(w))) {
          hit = i.name;
          break;
        }
      }
      if (hit != null) break;
    }
    setState(() => _icon = hit ?? (widget.parent == null ? 'category' : iconKey(widget.parent!.icon)));
  }

  void _choose(String icon) => setState(() {
    _icon = icon;
    _iconChosen = true;
  });

  Future<void> _pickIcon() async {
    final fallback = widget.parent == null ? 'category' : iconKey(widget.parent!.icon);
    final icon = await showOwnIconSheet(context, current: _icon, swatch: context.c.swatch(_hue), fallback: fallback);
    if (icon != null && mounted) _choose(icon);
  }

  Future<void> _pickCustomColour() async {
    final picked = await showColorPickerSheet(context, initial: (_custom ?? _hue).seed, icon: ms(_icon));
    if (picked == null || !mounted) return;
    setState(() => _hue = _custom = Hue.custom(picked));
  }

  void _create() {
    final store = context.read<KaasiStore>();
    final problem = store.categoryNameProblem(_name.text, income: widget.income, parentId: widget.parent?.id, exceptId: widget.editing?.id);
    if (problem != null) return setState(() => _tried = true);
    final e = widget.editing;
    if (e != null) {
      store.updateCategory(e.id, name: _name.text, iconName: _icon, hue: _hue);
      Navigator.of(context).pop(store.category(e.id));
      showToast(context, 'Saved.');
      return;
    }
    final cat = store.addCategory(name: _name.text, iconName: _icon, hue: _hue, income: widget.income, parentId: widget.parent?.id);
    Navigator.of(context).pop(cat);
  }

  Future<void> _delete() async {
    final store = context.read<KaasiStore>();
    final e = widget.editing!;
    final subs = e.isSub ? 0 : store.subcategoriesOf(e.id, archived: true).length;
    final ok = await confirmAction(
      context,
      title: 'Delete ${e.name}?',
      message: subs == 0 ? 'No entries use it. It will be removed for good.' : 'No entries use it. Its ${subs == 1 ? 'sub-category' : '$subs sub-categories'} will be removed too.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    store.deleteCategory(e.id);
    Navigator.of(context).pop();
    showToast(context, '${e.name} deleted.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final problem = _tried ? store.categoryNameProblem(_name.text, income: widget.income, parentId: widget.parent?.id, exceptId: widget.editing?.id) : null;
    final sw = c.swatch(_hue);

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: ts(13, 700, c.muted)),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.editing != null
              ? (widget.parent != null ? 'Edit sub-category' : 'Edit category')
              : (widget.parent != null ? 'New sub-category' : (widget.income ? 'New income category' : 'New expense category')),
          style: ts(20, 800, c.text),
        ),
        if (widget.parent != null) ...[const SizedBox(height: 2), Text('Inside ${widget.parent!.name}, in its colour', style: ts(13, 500, c.muted))],
        const SizedBox(height: 16),

        Row(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: EditableIcon(key: ValueKey('$_icon${_hue.name}'), icon: _icon, swatch: sw, onTap: _pickIcon),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 20,
                style: ts(17, 700, c.text),
                onSubmitted: (_) => _create(),
                decoration: InputDecoration(
                  hintText: widget.parent == null ? 'Name, e.g. Gym' : 'Name, e.g. ${_example(widget.parent!.name)}',
                  hintStyle: ts(17, 600, c.muted),
                  counterText: '',
                  filled: true,
                  fillColor: c.surface2,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
            ),
          ],
        ),
        if (problem != null) ...[const SizedBox(height: 8), Text(problem, style: ts(13, 600, c.warn))],
        if (widget.parent == null) ...[
          const SizedBox(height: 18),
          label('Colour'),
          HueRow(hue: _hue, custom: _custom, onPick: (h) => setState(() => _hue = h), onCustom: _pickCustomColour),
        ],
        const SizedBox(height: 14),
        PillButton(label: widget.editing != null ? 'Save changes' : (widget.parent == null ? 'Create category' : 'Create sub-category'), onTap: _create),
        if (widget.editing != null) ...[
          const SizedBox(height: 6),
          if (KaasiStore.lockedCategories.contains(widget.editing!.id))
            Center(child: Text('The app uses ${widget.editing!.name}, so it stays.', style: ts(12, 600, c.muted)))
          else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!widget.editing!.archived)
                  TextButton.icon(
                    onPressed: () {
                      final e = widget.editing!;
                      store.setCategoryArchived(e.id, true);
                      Navigator.of(context).pop();
                      showToast(context, '${e.name} archived. Its entries keep it.');
                    },
                    icon: AppIcon(ms('inventory_2'), size: 16, color: c.warn),
                    label: Text('Archive', style: ts(14, 700, c.warn)),
                  ),
                if (store.categoryDeleteProblem(widget.editing!.id) == null)
                  TextButton.icon(
                    onPressed: _delete,
                    icon: AppIcon(ms('delete'), size: 16, color: c.warn),
                    label: Text('Delete', style: ts(14, 700, c.warn)),
                  ),
              ],
            ),
            if (store.categoryDeleteProblem(widget.editing!.id) case final why?)
              Center(
                child: Text(why, textAlign: TextAlign.center, style: ts(12, 600, c.muted)),
              ),
          ],
        ],
      ],
    );
  }
}

String _example(String parent) => switch (parent.toLowerCase()) {
  'bills' => 'Gas',
  'food' => 'Coffee',
  'transport' => 'Fuel',
  'shopping' => 'Clothes',
  'health' => 'Medicine',
  'fun' => 'Movies',
  _ => 'Something specific',
};
