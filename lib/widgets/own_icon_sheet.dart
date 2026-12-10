import 'package:material_ui/material_ui.dart';

import '../data/emoji_catalog.dart';
import '../data/icon_catalog.dart';
import '../platform/platform.dart';
import '../services/icon_picture.dart';
import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

enum _Kind { symbol, emoji, photo }

/// Any icon, an emoji or a photo. Returns a symbol name, `emoji:…` or `img:…`; [fallback] when reset, null when closed.
Future<String?> showOwnIconSheet(BuildContext context, {required String current, required Swatch swatch, required String fallback}) =>
    showKaasiSheet<String>(context, (_) => _OwnIconSheet(current: current, swatch: swatch, fallback: fallback));

class _OwnIconSheet extends StatefulWidget {
  const _OwnIconSheet({required this.current, required this.swatch, required this.fallback});
  final String current;
  final Swatch swatch;
  final String fallback;

  @override
  State<_OwnIconSheet> createState() => _OwnIconSheetState();
}

class _OwnIconSheetState extends State<_OwnIconSheet> {
  final _search = TextEditingController();
  late _Kind _tab = widget.current.startsWith(imageIcon) ? _Kind.photo : (widget.current.startsWith(emojiIcon) ? _Kind.emoji : _Kind.symbol);
  bool _reading = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    setState(() => _reading = true);
    final pic = await pickIconPicture();
    if (!mounted) return;
    setState(() => _reading = false);
    if (pic != null) Navigator.of(context).pop(pic);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sw = widget.swatch;
    final q = _search.text.trim().toLowerCase();
    bool hit(String tags, String group) => q.isEmpty || tags.contains(q) || group.toLowerCase().contains(q);
    // Key to (group, spoken name, drawing).
    final items = _tab == _Kind.symbol
        ? {
            for (final i in iconCatalog.where((i) => i.name.replaceAll('_', ' ').contains(q) || hit(i.tags, i.group)))
              i.name: (i.group, i.name.replaceAll('_', ' '), AppIcon(ms(i.name), size: 24, color: i.name == widget.current ? sw.fg : c.text)),
          }
        : {for (final e in emojiCatalog.where((e) => hit(e.tags, e.group))) '$emojiIcon${e.emoji}': (e.group, e.tags.split(' ').first, EmojiGlyph(e.emoji, size: 28))};
    final groups = <String, List<String>>{};
    items.forEach((key, v) => groups.putIfAbsent(v.$1, () => []).add(key));
    final photo = widget.current.startsWith(imageIcon) ? widget.current : null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Icon', style: ts(20, 800, c.text)),
        const SizedBox(height: 14),
        Segmented<_Kind>(
          options: const {_Kind.symbol: 'Icons', _Kind.emoji: 'Emoji', _Kind.photo: 'Photo'},
          value: _tab,
          height: 40,
          onChanged: (k) => setState(() {
            _tab = k;
            _search.clear();
          }),
        ),
        const SizedBox(height: 10),
        if (_tab != _Kind.photo) ...[
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            style: ts(15, 500, c.text),
            decoration: InputDecoration(
              hintText: _tab == _Kind.emoji ? 'Search emoji' : 'Search icons',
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
          SizedBox(
            height: 280,
            child: groups.isEmpty
                ? Center(child: Text('No ${_tab == _Kind.emoji ? 'emoji' : 'icons'} match "${_search.text.trim()}".', style: ts(14, 500, c.muted)))
                : ListView(
                    children: [
                      for (final g in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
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
                                selected: key == widget.current,
                                label: items[key]!.$2,
                                child: Material(
                                  color: key == widget.current ? sw.bg : Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: BorderSide(color: key == widget.current ? sw.fg : Colors.transparent, width: 2),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(14),
                                    onTap: () => Navigator.of(context).pop(key),
                                    child: Center(child: items[key]!.$3),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
          ),
        ] else
          Container(
            height: 280,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.surface2,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: c.border),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_reading)
                  SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: c.link))
                else if (photo != null)
                  IconTile(icon: photo, swatch: sw, size: 88, iconSize: 44, radius: 26)
                else
                  IconTile(icon: ms('photo_library'), swatch: sw, size: 64, iconSize: 30, circle: true),
                const SizedBox(height: 14),
                Text(photo == null ? 'Use a photo as the icon' : 'Your photo', style: ts(16, 800, c.text)),
                const SizedBox(height: 4),
                Text(
                  'Kaasi keeps a small square from the middle of it${isBrowser ? ', saved on your phone' : ''}.',
                  textAlign: TextAlign.center,
                  style: ts(13, 500, c.muted, height: 1.35),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 220,
                  child: PillButton(label: photo == null ? 'Choose a photo' : 'Choose another', height: 46, primary: photo == null, onTap: _reading ? null : _pickPhoto),
                ),
              ],
            ),
          ),
        if (widget.current != widget.fallback) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(widget.fallback),
            child: Text(isOwnIcon(widget.current) ? (widget.current.startsWith(imageIcon) ? 'Remove photo' : 'Remove emoji') : 'Use the default icon', style: ts(15, 700, c.warn)),
          ),
        ],
      ],
    );
  }
}

/// An icon tile with a pencil badge; tapping it changes the icon.
class EditableIcon extends StatelessWidget {
  const EditableIcon({super.key, required this.icon, required this.swatch, required this.onTap, this.size = 56, this.circle = false});
  final String icon;
  final Swatch swatch;
  final VoidCallback onTap;
  final double size;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final badge = size * 0.42;
    return Semantics(
      button: true,
      label: 'Change icon',
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: size + 4,
          height: size + 4,
          child: Stack(
            children: [
              IconTile(icon: ms(icon), swatch: swatch, size: size, iconSize: size / 2, radius: size * 0.31, circle: circle),
              Positioned(
                right: 0,
                bottom: 0,
                child: Container(
                  width: badge,
                  height: badge,
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.bg, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: AppIcon(ms('edit'), size: badge * 0.55, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
