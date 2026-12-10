import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

/// Once a day: do the balances still match?
class MorningCheck extends StatelessWidget {
  const MorningCheck({super.key, required this.onFix, required this.button});

  final void Function(Account account) onFix;
  final Widget Function(String label, VoidCallback onTap) button;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    void done() {
      store.confirmBalances();
      showToast(context, 'Balances confirmed for today.');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconTile(icon: ms('wb_sunny'), swatch: c.swatch(Hue.orange), size: 40, iconSize: 20, circle: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Morning check', style: ts(16, 700, c.text)),
                  Text('Do these still match your bank and wallet?', style: ts(13, 500, c.muted)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Not today',
              onPressed: () => store.confirmBalances(),
              icon: AppIcon(ms('close'), size: 18, color: c.muted),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final a in store.moneyAccounts)
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onFix(a),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Row(
                  children: [
                    IconTile(icon: a.icon, swatch: c.swatch(a.hue), size: 32, iconSize: 16, radius: 10),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 600, c.text)),
                    ),
                    Text(store.hideAmounts ? '••••' : store.money(a.balance), style: ts(14, 700, a.balance < 0 ? c.warn : c.text)),
                    const SizedBox(width: 10),
                    Text('Fix', style: ts(13, 700, c.link)),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 10),
        button('Yes, they all match', done),
      ],
    );
  }
}
