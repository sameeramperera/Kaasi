import 'package:flutter/foundation.dart' show mapEquals;
import 'package:material_ui/material_ui.dart';

class Swatch {
  const Swatch(this.fg, this.bg);
  final Color fg;
  final Color bg;
}

/// A palette colour, or a custom one saved as #RRGGBB.
@immutable
class Hue {
  const Hue._(this.name, [this.rgb]);

  /// Only hue and vividness matter; lightness comes from the theme.
  factory Hue.custom(Color c) {
    final rgb = c.toARGB32() & 0xFFFFFF;
    return Hue._('#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}', rgb);
  }

  final String name;

  final int? rgb;

  bool get isCustom => rgb != null;

  Color get seed => isCustom ? Color(0xFF000000 | rgb!) : KaasiColors.light.swatch(this).fg;

  static const blue = Hue._('blue');
  static const orange = Hue._('orange');
  static const teal = Hue._('teal');
  static const purple = Hue._('purple');
  static const pink = Hue._('pink');
  static const cyan = Hue._('cyan');
  static const gray = Hue._('gray');
  static const green = Hue._('green');

  static const values = [blue, orange, teal, purple, pink, cyan, gray, green];

  static Hue parse(Object? v) {
    if (v is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v)) return Hue.custom(Color(0xFF000000 | int.parse(v.substring(1), radix: 16)));
    return values.firstWhere((h) => h.name == v, orElse: () => gray);
  }

  @override
  bool operator ==(Object other) => other is Hue && other.name == name;

  @override
  int get hashCode => name.hashCode;

  @override
  String toString() => 'Hue($name)';
}

/// Android 12+ wallpaper tones, keyed 0 … 1000.
@immutable
class WallpaperPalette {
  const WallpaperPalette({required this.accent, required this.neutral});

  factory WallpaperPalette.fromMap(Map<Object?, Object?> m) {
    Map<int, Color> tones(Object? v) => {
      if (v is Map)
        for (final e in v.entries) ?int.tryParse('${e.key}'): Color((e.value as num).toInt() | 0xFF000000),
    };
    return WallpaperPalette(accent: tones(m['accent']), neutral: tones(m['neutral']));
  }

  final Map<int, Color> accent;
  final Map<int, Color> neutral;

  bool get usable => accent.containsKey(600) && accent.containsKey(100) && neutral.containsKey(50);

  Map<String, Object?> toMap() => {
    'accent': {for (final e in accent.entries) '${e.key}': e.value.toARGB32()},
    'neutral': {for (final e in neutral.entries) '${e.key}': e.value.toARGB32()},
  };

  /// Kaasi's colours with the wallpaper's accent.
  KaasiColors apply(KaasiColors base) {
    if (!usable) return base;
    Color a(int t) => accent[t] ?? accent[600]!;
    Color n(int t) => neutral[t] ?? base.bg;
    return base.isDark
        ? base.copyWith(accent: a(600), accentTint: a(900), link: a(200), track: Color.alphaBlend(a(200).withValues(alpha: 0.10), base.track))
        : base.copyWith(
            accent: a(600),
            accentTint: a(100),
            link: a(700),
            bg: n(50),
            surface2: n(100),
            seg: n(100),
            track: Color.alphaBlend(a(600).withValues(alpha: 0.10), base.track),
          );
  }

  @override
  bool operator ==(Object other) => other is WallpaperPalette && mapEquals(other.accent, accent) && mapEquals(other.neutral, neutral);

  @override
  int get hashCode => Object.hashAll([...accent.values, ...neutral.values]);
}

@immutable
class KaasiColors extends ThemeExtension<KaasiColors> {
  const KaasiColors({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.border,
    required this.text,
    required this.muted,
    required this.link,
    required this.accent,
    required this.accentTint,
    required this.pos,
    required this.posTint,
    required this.warn,
    required this.nav,
    required this.inactive,
    required this.track,
    required this.seg,
    required this.thumb,
    required this.scrim,
    required this.shadow,
    required this.swatches,
  });

  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color border;
  final Color text;
  final Color muted;
  final Color link;
  final Color accent;
  final Color accentTint;
  final Color pos;
  final Color posTint;
  final Color warn;
  final Color nav;
  final Color inactive;
  final Color track;
  final Color seg;
  final Color thumb;
  final Color scrim;
  final List<BoxShadow> shadow;

  final Map<String, Swatch> swatches;

  Swatch swatch(Hue hue) => hue.isCustom ? customSwatch(hue.seed, dark: isDark) : swatches[hue.name]!;

  /// Picks tones by luminance, not HSL lightness, so any hue is as readable as the palette. Greys stay grey.
  static Swatch customSwatch(Color seed, {required bool dark}) {
    final h = HSLColor.fromColor(seed);
    final grey = h.saturation < 0.08;
    double sat(double lo, double hi) => grey ? h.saturation : h.saturation.clamp(lo, hi);
    return dark
        ? Swatch(_atLuminance(h.hue, sat(0.55, 1), 0.42), _atLuminance(h.hue, grey ? h.saturation : (h.saturation * 0.45).clamp(0.18, 0.42), 0.018))
        : Swatch(_atLuminance(h.hue, sat(0.45, 0.85), 0.13), _atLuminance(h.hue, grey ? h.saturation : (h.saturation * 0.9).clamp(0.35, 0.85), 0.86));
  }

  static Color _atLuminance(double hue, double saturation, double target) {
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 20; i++) {
      final mid = (lo + hi) / 2;
      HSLColor.fromAHSL(1, hue, saturation, mid).toColor().computeLuminance() < target ? lo = mid : hi = mid;
    }
    return HSLColor.fromAHSL(1, hue, saturation, (lo + hi) / 2).toColor();
  }

  static const _light = <String, Swatch>{
    'blue': Swatch(Color(0xFF2F5BEA), Color(0xFFE8EDFD)),
    'orange': Swatch(Color(0xFFB4561A), Color(0xFFFDEFE4)),
    'teal': Swatch(Color(0xFF0F7F6C), Color(0xFFE1F4F0)),
    'purple': Swatch(Color(0xFF6B4FD3), Color(0xFFEEEAFB)),
    'pink': Swatch(Color(0xFFC23E6C), Color(0xFFFBE8EF)),
    'cyan': Swatch(Color(0xFF0E7490), Color(0xFFE1F3F7)),
    'gray': Swatch(Color(0xFF4A4E57), Color(0xFFECECF1)),
    'green': Swatch(Color(0xFF0E7A52), Color(0xFFE2F3EA)),
  };

  static const _dark = <String, Swatch>{
    'blue': Swatch(Color(0xFF8AA8FF), Color(0xFF1C2442)),
    'orange': Swatch(Color(0xFFFFAE73), Color(0xFF35251A)),
    'teal': Swatch(Color(0xFF55D6BA), Color(0xFF123230)),
    'purple': Swatch(Color(0xFFB9A3FF), Color(0xFF272045)),
    'pink': Swatch(Color(0xFFFF93B9), Color(0xFF38202B)),
    'cyan': Swatch(Color(0xFF62CDEA), Color(0xFF132F38)),
    'gray': Swatch(Color(0xFFC0C2CC), Color(0xFF24252D)),
    'green': Swatch(Color(0xFF5BE0A4), Color(0xFF13302A)),
  };

  static const light = KaasiColors(
    isDark: false,
    bg: Color(0xFFF3F3F7),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF1F1F6),
    border: Color(0x12141428),
    text: Color(0xFF14141C),
    muted: Color(0xFF5E6070),
    link: Color(0xFF1D4ED8),
    accent: Color(0xFF2563EB),
    accentTint: Color(0xFFE6EEFE),
    pos: Color(0xFF0E7A52),
    posTint: Color(0xFFE2F3EA),
    warn: Color(0xFFB4461A),
    nav: Color(0xF7FFFFFF), // Near-opaque: blur is too slow on phones.
    inactive: Color(0xFF686A78),
    track: Color(0xFFE4E4EC),
    seg: Color(0xFFE7E7EF),
    thumb: Color(0xFFFFFFFF),
    scrim: Color(0x52141620),
    shadow: [
      BoxShadow(color: Color(0x0A101228), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(color: Color(0x0F101228), blurRadius: 28, offset: Offset(0, 10)),
    ],
    swatches: _light,
  );

  static const dark = KaasiColors(
    isDark: true,
    bg: Color(0xFF0B0C10),
    surface: Color(0xFF15161C),
    surface2: Color(0xFF1E2028),
    border: Color(0x14FFFFFF),
    text: Color(0xFFF2F2F6),
    muted: Color(0xFFA0A2AE),
    link: Color(0xFF7DB6FB),
    accent: Color(0xFF2563EB),
    accentTint: Color(0xFF132440),
    pos: Color(0xFF5BE0A4),
    posTint: Color(0xFF12302A),
    warn: Color(0xFFFF9A6B),
    nav: Color(0xF5181920),
    inactive: Color(0xFF9092A0),
    track: Color(0xFF262833),
    seg: Color(0xFF17181F),
    thumb: Color(0xFF2A2C36),
    scrim: Color(0x99000000),
    shadow: [],
    swatches: _dark,
  );

  @override
  KaasiColors copyWith({Color? bg, Color? surface2, Color? link, Color? accent, Color? accentTint, Color? seg, Color? track}) => KaasiColors(
    isDark: isDark,
    bg: bg ?? this.bg,
    surface: surface,
    surface2: surface2 ?? this.surface2,
    border: border,
    text: text,
    muted: muted,
    link: link ?? this.link,
    accent: accent ?? this.accent,
    accentTint: accentTint ?? this.accentTint,
    pos: pos,
    posTint: posTint,
    warn: warn,
    nav: nav,
    inactive: inactive,
    track: track ?? this.track,
    seg: seg ?? this.seg,
    thumb: thumb,
    scrim: scrim,
    shadow: shadow,
    swatches: swatches,
  );

  @override
  KaasiColors lerp(ThemeExtension<KaasiColors>? other, double t) => t < 0.5 ? this : (other as KaasiColors? ?? this);
}

extension KaasiContext on BuildContext {
  KaasiColors get c => Theme.of(this).extension<KaasiColors>()!;
}

const fontFamily = 'Inter';

/// Each weight is its own bundled file, so Android never fakes bold.
TextStyle ts(double size, int weight, Color color, {double? spacing, double? height}) {
  return TextStyle(fontFamily: fontFamily, fontSize: size, fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(3, 7)], color: color, letterSpacing: spacing, height: height);
}

ThemeData buildTheme(KaasiColors c) {
  final base = c.isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    colorScheme: base.colorScheme.copyWith(primary: c.accent, surface: c.surface, onSurface: c.text),
    textTheme: base.textTheme.apply(fontFamily: fontFamily, bodyColor: c.text, displayColor: c.text),
    splashFactory: InkRipple.splashFactory,
    extensions: [c],
  );
}
