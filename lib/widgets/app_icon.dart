import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Path of a bundled Material Symbols icon (Rounded, filled, weight 400). Emoji and picture icons are returned as
/// they are.
String ms(String name) => isOwnIcon(name) ? name : 'assets/icons/material/$name.svg';

/// Drawn with the bundled emoji font, so it looks the same in the browser.
const emojiIcon = 'emoji:';

/// Followed by a square PNG in base64.
const imageIcon = 'img:';

bool isOwnIcon(String icon) => icon.startsWith(emojiIcon) || icon.startsWith(imageIcon);

/// What is saved: a symbol's name, or the whole emoji or picture value.
String iconKey(String icon) => isOwnIcon(icon) ? icon : icon.split('/').last.replaceAll('.svg', '');

const emojiFont = 'KaasiEmoji';

class KaasiLogo extends StatelessWidget {
  const KaasiLogo({super.key, this.size = 32});
  final double size;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      'assets/brand/kaasi-${dark ? 'dark' : 'light'}.png',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Kaasi',
      gaplessPlayback: true,
    );
  }
}

class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 24, this.color});
  final String icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    if (icon.startsWith(emojiIcon)) return EmojiGlyph(icon.substring(emojiIcon.length), size: size);
    if (icon.startsWith(imageIcon)) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.28),
        child: IconPicture(icon, size: size),
      );
    }
    final c = color ?? IconTheme.of(context).color ?? const Color(0xFF000000);
    return SvgPicture.asset(icon, width: size, height: size, colorFilter: ColorFilter.mode(c, BlendMode.srcIn), excludeFromSemantics: true);
  }
}

class EmojiGlyph extends StatelessWidget {
  const EmojiGlyph(this.emoji, {super.key, this.size = 24});
  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: Text(
          emoji,
          textScaler: TextScaler.noScaling, // An icon keeps its size.
          style: TextStyle(fontFamily: emojiFont, fontSize: size * 0.86, height: 1, color: const Color(0xFF000000)),
          textHeightBehavior: const TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false),
          maxLines: 1,
          overflow: TextOverflow.visible,
        ),
      ),
    );
  }
}

/// Decoded once and cached.
class IconPicture extends StatelessWidget {
  const IconPicture(this.icon, {super.key, required this.size});
  final String icon;
  final double size;

  static final _decoded = <String, MemoryImage>{};

  static ImageProvider _image(String icon) {
    final hit = _decoded[icon];
    if (hit != null) return hit;
    if (_decoded.length > 64) _decoded.remove(_decoded.keys.first);
    Uint8List bytes;
    try {
      bytes = base64Decode(icon.substring(imageIcon.length));
    } catch (_) {
      bytes = Uint8List(0);
    }
    return _decoded[icon] = MemoryImage(bytes);
  }

  @override
  Widget build(BuildContext context) {
    return Image(
      image: _image(icon),
      width: size,
      height: size,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
    );
  }
}
