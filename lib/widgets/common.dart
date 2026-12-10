import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kaasi/widgets/app_icon.dart';

import '../theme/kaasi_theme.dart';
import '../data/kaasi_store.dart';
import 'layout.dart';

class KaasiCard extends StatelessWidget {
  const KaasiCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.radius = 26, this.color, this.shadow = true});
  final Widget child;

  final bool shadow;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: c.border),
        boxShadow: shadow ? c.shadow : null,
      ),
      child: child,
    );
  }
}

class GlowCard extends StatelessWidget {
  const GlowCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = c.isDark;
    final glowBlue = dark ? const Color(0x993B82F6) : const Color(0x4D3B82F6);
    final glowTeal = dark ? const Color(0x6126C99C) : const Color(0x3826C99C);
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        color: dark ? const Color(0xFF111218) : Colors.white,
        boxShadow: dark ? const [BoxShadow(color: Color(0x3D101228), blurRadius: 34, offset: Offset(0, 16))] : c.shadow,
      ),
      // The edge goes on top, or the glows would cover it.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: dark ? const Color(0x14FFFFFF) : c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: const Alignment(1, -1), radius: 1.1, colors: [glowBlue, glowBlue.withValues(alpha: 0)]),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(center: const Alignment(0.8, 1.3), radius: 0.9, colors: [glowTeal, glowTeal.withValues(alpha: 0)]),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, required this.swatch, this.size = 42, this.iconSize = 20, this.radius = 14, this.circle = false});
  final String icon;
  final Swatch swatch;
  final double size;
  final double iconSize;
  final double radius;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(circle ? size : radius);
    if (icon.startsWith(imageIcon)) {
      return ClipRRect(
        borderRadius: shape,
        child: ColoredBox(
          color: swatch.bg,
          child: IconPicture(icon, size: size),
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: swatch.bg, borderRadius: shape),
      alignment: Alignment.center,
      child: AppIcon(icon, size: icon.startsWith(emojiIcon) ? iconSize * 1.15 : iconSize, color: swatch.fg),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.label, required this.onTap, this.size = 44, this.filled = true, this.foreground, this.background});
  final String icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final bool filled;
  final Color? foreground;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: background ?? (filled ? c.surface : Colors.transparent),
        shape: CircleBorder(side: filled && background == null ? BorderSide(color: c.border) : BorderSide.none),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(child: AppIcon(icon, size: 20, color: foreground ?? c.text)),
          ),
        ),
      ),
    );
  }
}

class PillButton extends StatelessWidget {
  const PillButton({super.key, required this.label, required this.onTap, this.primary = true, this.height = 54, this.icon});
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final double height;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final enabled = onTap != null;
    final bg = !enabled ? c.track : (primary ? c.accent : c.surface2);
    final fg = !enabled ? c.muted : (primary ? Colors.white : c.text);
    return SizedBox(
      height: height,
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[AppIcon(icon!, size: 18, color: fg), const SizedBox(width: 8)],
                Text(label, style: ts(15, 700, fg)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Segmented<T> extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged, this.height = 44, this.subtitles, this.fontSize = 14});
  final Map<T, String> options;
  final Map<T, String>? subtitles;
  final T value;
  final ValueChanged<T> onChanged;
  final double height;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final keys = options.keys.toList();
    final index = keys.indexOf(value);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.seg, borderRadius: BorderRadius.circular(999)),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth / keys.length;
          return SizedBox(
            height: height,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: w * index,
                  top: 0,
                  bottom: 0,
                  width: w,
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.thumb,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [BoxShadow(color: Color(0x24101228), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final k in keys)
                      Expanded(
                        child: Semantics(
                          selected: k == value,
                          button: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onChanged(k),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(options[k]!, style: ts(fontSize, k == value ? 700 : 600, k == value ? c.text : c.muted)),
                                  if (subtitles?[k] != null) Text(subtitles![k]!, style: ts(12, 500, c.muted)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A pill outlined until picked, so it stands out on the page and on cards.
ShapeBorder chipShape(KaasiColors c, bool selected, {double? radius}) {
  final side = selected ? BorderSide.none : BorderSide(color: c.muted.withValues(alpha: 0.28), width: 1.2);
  return radius == null ? StadiumBorder(side: side) : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: side);
}

class ChoiceChipPill extends StatelessWidget {
  const ChoiceChipPill({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: selected ? c.accent : c.surface,
      shape: chipShape(c, selected),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(label, style: ts(13, selected ? 700 : 600, selected ? Colors.white : c.text)),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, top: 6),
    child: Text(text.toUpperCase(), style: ts(12, 700, context.c.muted, spacing: 0.7)),
  );
}

Future<T?> showKaasiSheet<T>(BuildContext context, Widget Function(BuildContext) builder) {
  final c = context.c;
  if (isDesktop(context)) {
    return showDialog<T>(
      context: context,
      barrierColor: c.scrim,
      builder: (ctx) => Dialog(
        backgroundColor: c.surface,
        insetPadding: const EdgeInsets.all(32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 22, 24, 22 + MediaQuery.of(ctx).viewInsets.bottom),
            child: SingleChildScrollView(child: builder(ctx)),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: c.surface,
    barrierColor: const Color(0x80050610),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 26 + MediaQuery.of(ctx).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(3)),
            ),
          ),
          const SizedBox(height: 14),
          // Scrolls when the content is taller than the space left.
          Flexible(child: SingleChildScrollView(child: builder(ctx))),
        ],
      ),
    ),
  );
}

Future<bool> confirmAction(BuildContext context, {required String title, required String message, required String action}) async {
  final c = context.c;
  final ok = await showDialog<bool>(
    context: context,
    barrierColor: c.scrim,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(title, style: ts(19, 800, c.text)),
      content: Text(message, style: ts(14, 500, c.muted, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Cancel', style: ts(14, 700, c.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(action, style: ts(14, 700, c.warn)),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Quick add waits for it before closing.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? lastToast;

/// With [onUndo], the toast has an Undo button and stays longer.
void showToast(BuildContext context, String message, {VoidCallback? onUndo}) {
  final c = context.c;
  final desktop = isDesktop(context);
  final width = MediaQuery.sizeOf(context).width;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  final duration = Duration(seconds: onUndo == null ? 4 : 6);
  lastToast = messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: duration,
      margin: desktop ? EdgeInsets.fromLTRB((width - 24 - 420).clamp(24, double.infinity), 0, 24, 24) : const EdgeInsets.fromLTRB(20, 0, 20, 100),
      padding: onUndo == null ? null : const EdgeInsets.fromLTRB(16, 6, 6, 6),
      backgroundColor: c.text,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      content: Row(
        children: [
          if (onUndo != null) _UndoCountdown(duration: duration, color: c.bg) else AppIcon(ms('check'), size: 18, color: c.bg),
          const SizedBox(width: 10),
          Expanded(child: Text(message, style: ts(14, 600, c.bg))),
          if (onUndo != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                messenger.hideCurrentSnackBar();
                onUndo();
              },
              style: TextButton.styleFrom(foregroundColor: c.bg, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 14)),
              child: Text('Undo', style: ts(14, 800, c.isDark ? KaasiColors.light.link : KaasiColors.dark.link)),
            ),
          ],
        ],
      ),
    ),
  );
}

/// A ring that empties with the seconds left to undo.
class _UndoCountdown extends StatefulWidget {
  const _UndoCountdown({required this.duration, required this.color});
  final Duration duration;
  final Color color;

  @override
  State<_UndoCountdown> createState() => _UndoCountdownState();
}

class _UndoCountdownState extends State<_UndoCountdown> with SingleTickerProviderStateMixin {
  late final _left = AnimationController(vsync: this, duration: widget.duration, value: 1)..reverse();

  @override
  void dispose() {
    _left.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 26,
        height: 26,
        child: AnimatedBuilder(
          animation: _left,
          builder: (context, _) => Stack(
            alignment: Alignment.center,
            children: [
              CircularProgressIndicator(value: _left.value, strokeWidth: 2, color: widget.color, backgroundColor: widget.color.withValues(alpha: 0.2)),
              Text('${(_left.value * widget.duration.inSeconds).ceil()}', style: ts(12, 800, widget.color)),
            ],
          ),
        ),
      ),
    );
  }
}

/// True to go ahead.
Future<bool> confirmOverdraw(BuildContext context, KaasiStore store, Map<String, double> changes) async {
  final low = store.overdraws(changes);
  if (low.isEmpty) return true;
  final lines = [for (final (a, after) in low) '${a.name} would go to ${store.money(after)}.'].join(' ');
  return confirmAction(context, title: low.length == 1 ? 'Below zero?' : 'Below zero on ${low.length} accounts?', message: '$lines Save anyway?', action: 'Save anyway');
}

/// An amount for a text field: 1250 stays 1250, 18.5 becomes 18.50.
String plainAmount(double v, {int decimals = 2}) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(decimals);

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

bool isToday(DateTime d) => _sameDay(d, DateTime.now());

/// "Today", "Yesterday", or the date in [pattern] ([otherYear] for a date in another year). With [dated], Today
/// and Yesterday are followed by the short date.
String dayLabel(DateTime date, {String pattern = 'd MMM', String? otherYear, bool dated = false}) {
  final now = DateTime.now();
  final word = isToday(date) ? 'Today' : (_sameDay(date, DateTime(now.year, now.month, now.day - 1)) ? 'Yesterday' : null);
  if (word != null) return dated ? '$word, ${DateFormat('d MMM').format(date)}' : word;
  return DateFormat(otherYear != null && date.year != now.year ? otherYear : pattern).format(date);
}

String groupDigits(String raw) {
  final s = raw.replaceAll(',', '');
  return s.replaceAllMapped(RegExp(r'\d+'), (m) {
    // Digits after a dot are decimals.
    if (m.start > 0 && s[m.start - 1] == '.') return m[0]!;
    final d = m[0]!;
    final out = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && (d.length - i) % 3 == 0) out.write(',');
      out.write(d[i]);
    }
    return out.toString();
  });
}

/// Keeps the cursor after the same digit.
class AmountInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    final grouped = groupDigits(text);
    if (grouped == text) return newValue;
    final cursor = newValue.selection.baseOffset.clamp(0, text.length);
    final keep = text.substring(0, cursor).replaceAll(',', '').length;
    var at = 0, seen = 0;
    while (at < grouped.length && seen < keep) {
      if (grouped[at] != ',') seen++;
      at++;
    }
    return TextEditingValue(
      text: grouped,
      selection: TextSelection.collapsed(offset: at),
    );
  }
}

double? parseAmount(String raw) {
  final s = raw.replaceAll(',', '').replaceAll('×', '*').replaceAll('x', '*').trim();
  if (s.isEmpty) return null;
  final plus = s.split('+');
  double total = 0;
  for (final part in plus) {
    final mul = part.split('*');
    double prod = 1;
    for (final m in mul) {
      final v = double.tryParse(m.trim());
      if (v == null) return null;
      prod *= v;
    }
    total += prod;
  }
  return total;
}

/// Each number keeps at most [decimals] decimals; a sum cannot start with or repeat an operator.
String applyAmountKey(String text, String key, {int decimals = 2}) {
  bool isOp(String ch) => ch == '+' || ch == '×';
  final term = text.split(RegExp('[+×]')).last;
  switch (key) {
    case '⌫':
      return text.isEmpty ? text : text.substring(0, text.length - 1);
    case '=':
      if (!text.contains(RegExp('[+×]'))) return text;
      final v = parseAmount(text.replaceAll(RegExp(r'[+×.]$'), ''));
      if (v == null) return text;
      final fixed = v.toStringAsFixed(decimals);
      return fixed.contains('.') ? fixed.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '') : fixed;
    case '+':
    case '×':
      if (text.isEmpty) return text;
      final base = text.endsWith('.') ? text.substring(0, text.length - 1) : text;
      if (base.isEmpty) return base;
      return isOp(base[base.length - 1]) ? base.substring(0, base.length - 1) + key : base + key;
    case '.':
      if (decimals == 0 || term.contains('.')) return text;
      return text + (term.isEmpty ? '0.' : '.');
    default:
      if (text.length >= 24) return text;
      final dot = term.indexOf('.');
      if (dot >= 0 && term.length - dot > decimals) return text;
      if (term == '0') return text.substring(0, text.length - 1) + key;
      return text + key;
  }
}

class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.96});
  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(scale: _down ? widget.scale : 1, duration: const Duration(milliseconds: 120), curve: Curves.easeOut, child: widget.child),
  );
}
