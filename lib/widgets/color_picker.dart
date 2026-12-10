import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

/// Hue and vividness only; lightness comes from the theme.
Future<Color?> showColorPickerSheet(BuildContext context, {required Color initial, required String icon}) =>
    showKaasiSheet<Color>(context, (_) => _ColorPicker(initial: initial, icon: icon));

class _ColorPicker extends StatefulWidget {
  const _ColorPicker({required this.initial, required this.icon});
  final Color initial;
  final String icon;

  @override
  State<_ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<_ColorPicker> {
  late double _hue = HSLColor.fromColor(widget.initial).hue;
  late double _sat = HSLColor.fromColor(widget.initial).saturation;
  late final _hex = TextEditingController(text: _hexOf(_color));
  final _hexFocus = FocusNode();

  Color get _color => HSLColor.fromAHSL(1, _hue, _sat, 0.5).toColor();

  static String _hexOf(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  @override
  void dispose() {
    _hex.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _set({double? hue, double? sat}) => setState(() {
    _hue = hue ?? _hue;
    _sat = sat ?? _sat;
    if (!_hexFocus.hasFocus) _hex.text = _hexOf(_color);
  });

  void _typed(String v) {
    if (v.length != 6) return;
    final hsl = HSLColor.fromColor(Color(0xFF000000 | int.parse(v, radix: 16)));
    setState(() {
      _hue = hsl.hue;
      _sat = hsl.saturation;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget preview(bool dark) {
      final sw = KaasiColors.customSwatch(_color, dark: dark);
      final bg = dark ? KaasiColors.dark.surface2 : KaasiColors.light.surface2;
      return Expanded(
        child: Container(
          height: 84,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconTile(icon: widget.icon, swatch: sw, size: 48, iconSize: 24, radius: 15),
              const SizedBox(width: 10),
              Text(dark ? 'Dark' : 'Light', style: ts(13, 700, dark ? KaasiColors.dark.muted : KaasiColors.light.muted)),
            ],
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Your own colour', style: ts(20, 800, c.text)),
        const SizedBox(height: 2),
        Text('Kaasi makes it light or deep to suit each theme.', style: ts(13, 500, c.muted)),
        const SizedBox(height: 16),
        Row(children: [preview(false), const SizedBox(width: 10), preview(true)]),
        const SizedBox(height: 20),
        Text('Colour', style: ts(13, 700, c.muted)),
        const SizedBox(height: 10),
        _GradientSlider(
          label: 'Colour',
          value: _hue / 360,
          thumb: HSLColor.fromAHSL(1, _hue, 1, 0.5).toColor(),
          colors: [for (var h = 0; h <= 360; h += 30) HSLColor.fromAHSL(1, h.toDouble(), 1, 0.5).toColor()],
          onChanged: (v) => _set(hue: v * 360),
        ),
        const SizedBox(height: 18),
        Text('Vividness', style: ts(13, 700, c.muted)),
        const SizedBox(height: 10),
        _GradientSlider(
          label: 'Vividness',
          value: _sat,
          thumb: _color,
          colors: [HSLColor.fromAHSL(1, _hue, 0, 0.5).toColor(), HSLColor.fromAHSL(1, _hue, 1, 0.5).toColor()],
          onChanged: (v) => _set(sat: v),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 132,
              child: TextField(
                controller: _hex,
                focusNode: _hexFocus,
                onChanged: _typed,
                maxLength: 6,
                style: ts(15, 600, c.text, spacing: 0.5),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')), _UpperCase()],
                decoration: InputDecoration(
                  prefixText: '#',
                  prefixStyle: ts(15, 600, c.muted),
                  counterText: '',
                  isDense: true,
                  filled: true,
                  fillColor: c.surface2,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('or type a colour code', style: ts(12, 500, c.muted))),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(context).pop()),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: PillButton(label: 'Use this colour', onTap: () => Navigator.of(context).pop(_color)),
            ),
          ],
        ),
      ],
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) => newValue.copyWith(text: newValue.text.toUpperCase());
}

class _GradientSlider extends StatelessWidget {
  const _GradientSlider({required this.label, required this.value, required this.thumb, required this.colors, required this.onChanged});
  final String label;
  final double value;
  final Color thumb;
  final List<Color> colors;
  final ValueChanged<double> onChanged;

  static const _height = 30.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void step(double by) => onChanged((value + by).clamp(0, 1));
    return Semantics(
      slider: true,
      label: label,
      value: '${(value * 100).round()}%',
      increasedValue: '${((value + 0.02).clamp(0, 1) * 100).round()}%',
      decreasedValue: '${((value - 0.02).clamp(0, 1) * 100).round()}%',
      onIncrease: () => step(0.02),
      onDecrease: () => step(-0.02),
      child: Focus(
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
          if (e.logicalKey == LogicalKeyboardKey.arrowRight) step(0.02);
          if (e.logicalKey == LogicalKeyboardKey.arrowLeft) step(-0.02);
          return e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.arrowLeft ? KeyEventResult.handled : KeyEventResult.ignored;
        },
        child: LayoutBuilder(
          builder: (_, box) {
            final w = box.maxWidth;
            void at(Offset p) => onChanged(((p.dx - _height / 2) / (w - _height)).clamp(0, 1));
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => at(d.localPosition),
              onHorizontalDragStart: (d) => at(d.localPosition),
              onHorizontalDragUpdate: (d) => at(d.localPosition),
              child: SizedBox(
                height: _height + 6,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: _height,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_height),
                        gradient: LinearGradient(colors: colors),
                        border: Border.all(color: c.border),
                      ),
                    ),
                    Positioned(
                      left: value * (w - _height) - 3,
                      child: Container(
                        width: _height + 6,
                        height: _height + 6,
                        decoration: BoxDecoration(
                          color: thumb,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 6, offset: Offset(0, 2))],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The theme colours, then one of your own.
class HueRow extends StatelessWidget {
  const HueRow({super.key, required this.hue, required this.custom, required this.onPick, required this.onCustom});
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
