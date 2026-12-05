import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kasi_store.dart';
import '../data/models.dart';
import '../theme/kasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

class SpendingTiles extends StatelessWidget {
  const SpendingTiles({super.key, required this.cats, required this.total, required this.onOpen});
  final List<MapEntry<Category, double>> cats;
  final double total;
  final ValueChanged<Category> onOpen;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KasiStore>();
    final c = context.c;
    final muted = c.isDark ? const Color(0xFFC3C5CF) : const Color(0xFF4A4C5A);
    int pct(double v) => total == 0 ? 0 : (v / total * 100).round();

    Widget tile(MapEntry<Category, double> e, {bool big = false, bool small = false}) {
      final sw = c.swatch(e.key.hue);
      return PressScale(
        child: Material(
          color: sw.bg,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            splashColor: sw.fg.withValues(alpha: 0.18),
            highlightColor: sw.fg.withValues(alpha: 0.10),
            // Let the press show before the list opens.
            onTap: () => Future.delayed(const Duration(milliseconds: 120), () => onOpen(e.key)),
            child: Padding(
              padding: small ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10) : const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: small ? MainAxisAlignment.center : MainAxisAlignment.spaceBetween,
                children: [
                  if (!small) AppIcon(e.key.icon, size: big ? 20 : 18, color: sw.fg),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(small ? e.key.name : '${e.key.name} · ${pct(e.value)}%', style: ts(12, 600, muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(store.hideAmounts ? '••••' : store.money(e.value, cents: false), maxLines: 1, style: ts(big ? 20 : (small ? 13 : 15), 800, c.text)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final top = cats.take(3).toList();
    final rest = cats.skip(3).toList();
    return Column(
      children: [
        SizedBox(
          height: 192,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: tile(top[0], big: true)),
              if (top.length > 1) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: tile(top[1])),
                      if (top.length > 2) ...[const SizedBox(height: 8), Expanded(child: tile(top[2]))],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        for (var r = 0; r < rest.length; r += 3) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = r; i < r + 3; i++) ...[if (i > r) const SizedBox(width: 8), Expanded(child: i < rest.length ? tile(rest[i], small: true) : const SizedBox())],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
