import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../../theme/kaasi_theme.dart';
import '../assets_screen.dart';
import 'web_kit.dart';

class WebAssets extends StatelessWidget {
  const WebAssets({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    final n = store.assets.length;
    return WebPage(
      title: 'Assets',
      subtitle: '$n ${n == 1 ? 'asset' : 'assets'}',
      actions: [
        WebButton(label: 'New type', icon: 'category', onTap: () => showAssetTypeSheet(context)),
        WebButton(label: 'Add asset', icon: 'add', onTap: () => showAssetSheet(context)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WebGrid(
            minWidth: 220,
            children: [
              StatCard(label: 'Total value', value: amt(store.assetsTotal), note: 'Counted in your net worth'),
              StatCard(label: 'Net worth', value: amt(store.netWorth), note: 'Accounts and assets, minus what you owe'),
            ],
          ),
          const SizedBox(height: 16),
          if (store.assets.isEmpty)
            WebCard(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    Text('No assets yet', style: ts(16, 700, c.text)),
                    const SizedBox(height: 4),
                    Text('Add your home, vehicle, gold or investments to see your full net worth.', textAlign: TextAlign.center, style: ts(13, 500, c.muted)),
                  ],
                ),
              ),
            )
          else
            WebGrid(
              minWidth: 360,
              fill: false,
              children: [
                for (final k in store.assetTypes)
                  if (store.assets.any((a) => store.assetType(a.kind).id == k.id))
                    WebCard(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 6), child: WebLabel(k.label.toUpperCase())),
                          for (final a in store.assets.where((a) => store.assetType(a.kind).id == k.id)) AssetRow(asset: a),
                        ],
                      ),
                    ),
              ],
            ),
        ],
      ),
    );
  }
}
