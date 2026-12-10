import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/kaasi_theme.dart';
import 'app_icon.dart';

/// In-app number pad: the phone's number keyboard has no + key. A computer keyboard works too, unless a text
/// field has focus.
class AmountKeypad extends StatefulWidget {
  const AmountKeypad({super.key, required this.onKey, required this.onClear, required this.onDone, this.showPad = true});
  final ValueChanged<String> onKey;
  final VoidCallback onClear;
  final VoidCallback onDone;

  final bool showPad;

  static String? keyFor(KeyEvent e) {
    if (e.logicalKey == LogicalKeyboardKey.backspace) return '⌫';
    if (e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter) return '✓';
    final ch = e.character;
    if (ch == null) return null;
    if (RegExp(r'^[0-9.+=]$').hasMatch(ch)) return ch;
    if (ch == '*' || ch == 'x' || ch == 'X') return '×';
    return null;
  }

  @override
  State<AmountKeypad> createState() => _AmountKeypadState();
}

class _AmountKeypadState extends State<AmountKeypad> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_hardKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_hardKey);
    super.dispose();
  }

  bool _hardKey(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return false;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false; // A sheet or page is on top.
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (typing) return false;
    final k = AmountKeypad.keyFor(e);
    if (k == null) return false;
    k == '✓' ? widget.onDone() : widget.onKey(k);
    return true;
  }

  static const _rows = [
    ['1', '2', '3', '⌫'],
    ['4', '5', '6', '+'],
    ['7', '8', '9', '×'],
    ['.', '0', '=', '✓'],
  ];

  VoidCallback get onDone => widget.onDone;
  ValueChanged<String> get onKey => widget.onKey;
  VoidCallback get onClear => widget.onClear;

  @override
  Widget build(BuildContext context) {
    if (!widget.showPad) return const SizedBox.shrink();
    final c = context.c;
    Widget key(String k) {
      final op = k == '+' || k == '×' || k == '=';
      final done = k == '✓';
      final bg = done ? c.accent : (op ? c.accentTint : c.surface);
      final fg = done ? Colors.white : (op ? c.link : c.text);
      final label = switch (k) {
        '⌫' => 'Delete',
        '✓' => 'Done',
        '=' => 'Add up',
        '×' => 'Times',
        '+' => 'Plus',
        '.' => 'Decimal point',
        _ => k,
      };
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            child: Material(
              color: bg,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  HapticFeedback.selectionClick();
                  done ? onDone() : onKey(k);
                },
                onLongPress: k == '⌫'
                    ? () {
                        HapticFeedback.mediumImpact();
                        onClear();
                      }
                    : null,
                child: SizedBox(
                  height: 52,
                  child: Center(
                    child: switch (k) {
                      '⌫' => AppIcon(ms('backspace'), size: 22, color: fg),
                      '✓' => AppIcon(ms('check'), size: 24, color: fg),
                      _ => Text(k, style: ts(op ? 24 : 22, op ? 600 : 700, fg)),
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: c.surface2,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final r in _rows) Row(children: [for (final k in r) key(k)]),
        ],
      ),
    );
  }
}
