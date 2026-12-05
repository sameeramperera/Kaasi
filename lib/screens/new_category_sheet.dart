import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/emoji_catalog.dart';
import '../data/kasi_store.dart';
import '../data/icon_catalog.dart';
import '../data/models.dart';
import '../platform/platform.dart';
import '../services/icon_picture.dart';
import '../theme/kasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';

Future<Category?> showNewCategorySheet(BuildContext context, {required bool income, Category? parent}) =>
    showKasiSheet<Category>(context, (_) => _NewCategory(income: income, parent: parent));

Future<void> showEditCategorySheet(BuildContext context, Category category) {
  final store = context.read<KasiStore>();
  return showKasiSheet<Category>(context, (_) => _NewCategory(income: category.isIncome, parent: category.isSub ? store.category(category.parentId) : null, editing: category));
}

enum _IconKind { symbol, emoji, photo }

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
  final _search = TextEditingController();

  /// A symbol name, `emoji:…` or `img:…` (see [iconKey]).
  late String _icon = (widget.editing ?? widget.parent) == null ? 'category' : iconKey((widget.editing ?? widget.parent)!.icon);
  late Hue _hue = widget.editing?.hue ?? widget.parent?.hue ?? Hue.blue;

  late Hue? _custom = _hue.isCustom ? _hue : null;
  late _IconKind _tab = _icon.startsWith(emojiIcon) ? _IconKind.emoji : (_icon.startsWith(imageIcon) ? _IconKind.photo : _IconKind.symbol);

  late String? _photo = _icon.startsWith(imageIcon) ? _icon : null;
  bool _readingPhoto = false;
  late bool _iconChosen = widget.editing != null; // Stop suggesting once the user picks an icon.
  bool _tried = false; // Show name problems only after the first Create tap.

  @override
  void initState() {
    super.initState();
    _name.text = widget.editing?.name ?? '';
    _name.addListener(_suggest);
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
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

  bool _matches(String q, String name, String tags, String group) => q.isEmpty || name.contains(q) || tags.contains(q) || group.toLowerCase().contains(q);

  Future<void> _pickPhoto() async {
    setState(() => _readingPhoto = true);
    final icon = await pickIconPicture();
    if (!mounted) return;
    setState(() => _readingPhoto = false);
    if (icon == null) return;
    _photo = icon;
    _choose(icon);
  }

  Future<void> _pickCustomColour() async {
    final picked = await showColorPickerSheet(context, initial: (_custom ?? _hue).seed, icon: ms(_icon));
    if (picked == null || !mounted) return;
    setState(() => _hue = _custom = Hue.custom(picked));
  }

  void _create() {
    final store = context.read<KasiStore>();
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
    final store = context.read<KasiStore>();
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
    final store = context.watch<KasiStore>();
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
              child: IconTile(key: ValueKey('$_icon${_hue.name}'), icon: ms(_icon), swatch: sw, size: 56, iconSize: 28, radius: 18),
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
        const SizedBox(height: 18),

        if (widget.parent == null) ...[
          label('Colour'),
          _ColourRow(hue: _hue, custom: _custom, onPick: (h) => setState(() => _hue = h), onCustom: _pickCustomColour),
          const SizedBox(height: 16),
        ],
        label('Icon'),
        Segmented<_IconKind>(
          options: const {_IconKind.symbol: 'Icons', _IconKind.emoji: 'Emoji', _IconKind.photo: 'Photo'},
          value: _tab,
          height: 40,
          onChanged: (k) => setState(() {
            _tab = k;
            _search.clear();
            // A photo chosen earlier is the icon again.
            if (k == _IconKind.photo && _photo != null) _choose(_photo!);
          }),
        ),
        const SizedBox(height: 10),
        if (_tab != _IconKind.photo) ...[
          TextField(
            controller: _search,
            style: ts(15, 500, c.text),
            decoration: InputDecoration(
              hintText: _tab == _IconKind.emoji ? 'Search emoji' : 'Search icons',
              hintStyle: ts(15, 500, c.muted),
              prefixIcon: Padding(
                padding: const EdgeInsets.all(12),
                child: AppIcon(ms('search'), size: 20, color: c.muted),
              ),
              isDense: true,
              filled: true,
              fillColor: c.surface2,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          height: _tab == _IconKind.photo ? 300 : 250,
          child: switch (_tab) {
            _IconKind.symbol => _grid(
              c,
              sw,
              {for (final i in iconCatalog.where((i) => _matches(_search.text.trim().toLowerCase(), i.name.replaceAll('_', ' '), i.tags, i.group))) i.name: i.group},
              (key, selected) => AppIcon(ms(key), size: 24, color: selected ? sw.fg : c.text),
              (key) => key.replaceAll('_', ' '),
              'icons',
            ),
            _IconKind.emoji => _grid(
              c,
              sw,
              {for (final e in emojiCatalog.where((e) => _matches(_search.text.trim().toLowerCase(), '', e.tags, e.group))) '$emojiIcon${e.emoji}': e.group},
              (key, _) => EmojiGlyph(key.substring(emojiIcon.length), size: 28),
              (key) => emojiCatalog.firstWhere((e) => '$emojiIcon${e.emoji}' == key).tags.split(' ').first,
              'emoji',
            ),
            _IconKind.photo => _photoPane(c, sw),
          },
        ),
        const SizedBox(height: 14),
        PillButton(label: widget.editing != null ? 'Save changes' : (widget.parent == null ? 'Create category' : 'Create sub-category'), onTap: _readingPhoto ? null : _create),
        if (widget.editing != null) ...[
          const SizedBox(height: 6),
          if (KasiStore.lockedCategories.contains(widget.editing!.id))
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

  Widget _grid(KasiColors c, Swatch sw, Map<String, String> items, Widget Function(String key, bool selected) draw, String Function(String key) name, String what) {
    if (items.isEmpty) return Center(child: Text('No $what match "${_search.text.trim()}".', style: ts(14, 500, c.muted)));
    final groups = <String, List<String>>{};
    items.forEach((key, group) => groups.putIfAbsent(group, () => []).add(key));
    return ListView(
      children: [
        for (final g in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 6),
            child: Text(g.key, style: ts(12, 700, c.muted)),
          ),
          GridView.count(
            crossAxisCount: 6,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final key in g.value)
                Semantics(
                  button: true,
                  selected: key == _icon,
                  label: name(key),
                  child: Material(
                    color: key == _icon ? sw.bg : Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: key == _icon ? sw.fg : Colors.transparent, width: 2),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _choose(key),
                      child: Center(child: draw(key, key == _icon)),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _photoPane(KasiColors c, Swatch sw) {
    final photo = _photo;
    return Container(
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_readingPhoto)
            SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: c.link))
          else if (photo != null)
            IconTile(icon: photo, swatch: sw, size: 88, iconSize: 44, radius: 26)
          else
            IconTile(icon: ms('photo_library'), swatch: sw, size: 64, iconSize: 30, circle: true),
          const SizedBox(height: 14),
          Text(photo == null ? 'Use a photo as the icon' : 'Your photo', style: ts(16, 800, c.text)),
          const SizedBox(height: 4),
          Text(
            'Kasi keeps a small square from the middle of it${isBrowser ? ', saved on your phone with your categories' : ''}.',
            textAlign: TextAlign.center,
            style: ts(13, 500, c.muted, height: 1.35),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 220,
            child: PillButton(label: photo == null ? 'Choose a photo' : 'Choose another', height: 46, primary: photo == null, onTap: _readingPhoto ? null : _pickPhoto),
          ),
        ],
      ),
    );
  }
}

class _ColourRow extends StatelessWidget {
  const _ColourRow({required this.hue, required this.custom, required this.onPick, required this.onCustom});
  final Hue hue;
  final Hue? custom;
  final ValueChanged<Hue> onPick;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(
      builder: (_, box) {
        final d = ((box.maxWidth - 8 * 6) / 9).clamp(26.0, 36.0);
        Widget dot({required bool selected, required String label, required VoidCallback onTap, required Decoration fill, required Color ring, Widget? child}) => Semantics(
          button: true,
          selected: selected,
          label: label,
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: d,
              height: d,
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? ring : Colors.transparent, width: 2.5),
              ),
              child: Container(decoration: fill, alignment: Alignment.center, child: child),
            ),
          ),
        );

        final customOn = hue.isCustom;
        final csw = custom == null ? null : c.swatch(custom!);
        return SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final h in Hue.values)
                dot(
                  selected: h == hue,
                  label: h.name,
                  onTap: () => onPick(h),
                  ring: c.swatch(h).fg,
                  fill: BoxDecoration(color: c.swatch(h).bg, shape: BoxShape.circle),
                  child: Container(
                    width: d * 0.36,
                    height: d * 0.36,
                    decoration: BoxDecoration(color: c.swatch(h).fg, shape: BoxShape.circle),
                  ),
                ),
              dot(
                selected: customOn,
                label: customOn ? 'Your colour, change it' : 'Pick your own colour',
                onTap: () => custom != null && !customOn ? onPick(custom!) : onCustom(),
                ring: csw?.fg ?? c.text,
                fill: csw == null
                    ? const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(
                          colors: [Color(0xFFFF5A5A), Color(0xFFFFC53D), Color(0xFF52D273), Color(0xFF3DB7FF), Color(0xFF8C6CFF), Color(0xFFFF5AC8), Color(0xFFFF5A5A)],
                        ),
                      )
                    : BoxDecoration(color: csw.bg, shape: BoxShape.circle),
                child: csw == null
                    ? Container(
                        width: d * 0.46,
                        height: d * 0.46,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: AppIcon(ms('add'), size: d * 0.34, color: const Color(0xFF14141C)),
                      )
                    : customOn
                    ? AppIcon(ms('edit'), size: d * 0.4, color: csw.fg)
                    : Container(
                        width: d * 0.36,
                        height: d * 0.36,
                        decoration: BoxDecoration(color: csw.fg, shape: BoxShape.circle),
                      ),
              ),
            ],
          ),
        );
      },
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
