import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart' show BigAmountField;

/// Add when [asset] is null, otherwise edit or delete it.
Future<void> showAssetSheet(BuildContext context, {Asset? asset}) {
  final store = context.read<KaasiStore>();
  final name = TextEditingController(text: asset?.name ?? '');
  final value = TextEditingController(text: asset == null ? '' : groupDigits(plainAmount(asset.value)));
  var kind = asset?.kind ?? AssetKind.property.name;
  return showKaasiSheet<void>(context, (ctx) {
    final c = ctx.c;
    return StatefulBuilder(
      builder: (ctx, set) {
        final amount = parseAmount(value.text);
        final ok = name.text.trim().isNotEmpty && amount != null && amount >= 0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(asset == null ? 'Add asset' : 'Edit asset', style: ts(19, 800, c.text)),
            const SizedBox(height: 14),
            Text('What is it?', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: c.surface2,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: c.border),
              ),
              child: TextField(
                controller: name,
                autofocus: asset == null,
                maxLength: 40,
                onChanged: (_) => set(() {}),
                style: ts(15, 600, c.text),
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'e.g. House, car, gold chain', hintStyle: ts(15, 500, c.muted)),
              ),
            ),
            const SizedBox(height: 14),
            Text('Type', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in store.assetTypes) ChoiceChipPill(label: t.label, selected: kind == t.id, onTap: () => set(() => kind = t.id)),
                _NewTypeChip(
                  onTap: () async {
                    final id = await showAssetTypeSheet(ctx);
                    if (id != null) set(() => kind = id);
                  },
                ),
              ],
            ),
            if (!store.assetType(kind).builtIn)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () async {
                    await showAssetTypeSheet(ctx, type: store.assetType(kind));
                    set(() {
                      if (store.assetType(kind).id != kind) kind = AssetKind.other.name;
                    });
                  },
                  child: Text('Edit type "${store.assetType(kind).label}"', style: ts(13, 700, c.link)),
                ),
              ),
            const SizedBox(height: 14),
            BigAmountField(label: 'What is it worth today?', controller: value, symbol: store.currency.symbol, autofocus: false, onChanged: () => set(() {})),
            const SizedBox(height: 18),
            PillButton(
              label: asset == null ? 'Add asset' : 'Save',
              onTap: !ok
                  ? null
                  : () {
                      final id = store.saveAsset(id: asset?.id, name: name.text.trim(), kind: kind, value: amount);
                      Navigator.of(ctx).pop();
                      final old = asset;
                      showToast(
                        context,
                        old == null ? 'Added ${name.text.trim()}.' : 'Saved ${name.text.trim()}.',
                        onUndo: () => old == null ? store.deleteAsset(id) : store.saveAsset(id: old.id, name: old.name, kind: old.kind, value: old.value),
                      );
                    },
            ),
            if (asset != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final yes = await confirmAction(ctx, title: 'Delete ${asset.name}?', message: 'It comes off your net worth.', action: 'Delete');
                  if (!yes || !ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  store.deleteAsset(asset.id);
                  if (!context.mounted) return;
                  showToast(
                    context,
                    'Deleted ${asset.name}.',
                    onUndo: () => store.saveAsset(id: asset.id, name: asset.name, kind: asset.kind, value: asset.value),
                  );
                },
                child: Text('Delete', style: ts(15, 700, c.warn)),
              ),
            ],
          ],
        );
      },
    );
  });
}

class _NewTypeChip extends StatelessWidget {
  const _NewTypeChip({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(side: BorderSide(color: c.border, width: 1.2)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(ms('add'), size: 18, color: c.link),
              const SizedBox(width: 4),
              Text('New type', style: ts(13, 700, c.link)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Symbols offered for a new asset type.
const _typeSymbols = [
  'category',
  'house',
  'apartment',
  'yard',
  'two_wheeler',
  'directions_boat',
  'diamond',
  'watch',
  'savings',
  'candlestick_chart',
  'computer',
  'photo_camera',
  'piano',
  'chair',
  'pets',
  'agriculture',
  'business_center',
  'workspace_premium',
];

/// Makes or edits a custom asset type; returns its id, or null when cancelled or deleted.
Future<String?> showAssetTypeSheet(BuildContext context, {AssetType? type}) {
  final store = context.read<KaasiStore>();
  final name = TextEditingController(text: type?.label ?? '');
  var icon = type?.icon ?? 'category';
  var hue = type?.hue ?? Hue.teal;
  return showKaasiSheet<String>(context, (ctx) {
    final c = ctx.c;
    return StatefulBuilder(
      builder: (ctx, set) {
        final ok = name.text.trim().isNotEmpty;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(type == null ? 'New asset type' : 'Edit asset type', style: ts(19, 800, c.text)),
            const SizedBox(height: 14),
            Row(
              children: [
                IconTile(icon: ms(icon), swatch: c.swatch(hue), size: 48, iconSize: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: c.surface2,
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: c.border),
                    ),
                    child: TextField(
                      controller: name,
                      autofocus: type == null,
                      maxLength: 30,
                      onChanged: (_) => set(() {}),
                      style: ts(15, 600, c.text),
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'e.g. Land, art, crypto', hintStyle: ts(15, 500, c.muted)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Icon', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in _typeSymbols)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => set(() => icon = s),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: icon == s ? c.accentTint : c.surface2,
                        border: Border.all(color: icon == s ? c.link : c.border, width: icon == s ? 2 : 1),
                      ),
                      alignment: Alignment.center,
                      child: AppIcon(ms(s), size: 20, color: icon == s ? c.link : c.muted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text('Colour', style: ts(12, 700, c.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final h in Hue.values)
                  GestureDetector(
                    onTap: () => set(() => hue = h),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.swatch(h).fg,
                        border: Border.all(color: hue == h ? c.text : Colors.transparent, width: 2.5),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            PillButton(
              label: type == null ? 'Add type' : 'Save',
              onTap: !ok ? null : () => Navigator.of(ctx).pop(store.saveAssetType(id: type?.id, label: name.text.trim(), icon: icon, hue: hue)),
            ),
            if (type != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final n = store.assets.where((a) => a.kind == type.id).length;
                  final yes = await confirmAction(
                    ctx,
                    title: 'Delete ${type.label}?',
                    message: n == 0 ? 'No assets use it.' : '$n ${n == 1 ? 'asset moves' : 'assets move'} to Other.',
                    action: 'Delete',
                  );
                  if (!yes || !ctx.mounted) return;
                  store.deleteAssetType(type.id);
                  Navigator.of(ctx).pop();
                },
                child: Text('Delete type', style: ts(15, 700, c.warn)),
              ),
            ],
          ],
        );
      },
    );
  });
}

class AssetsScreen extends StatelessWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final hidden = store.hideAmounts;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(child: Text('Assets', style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(icon: ms('add'), label: 'Add asset', onTap: () => showAssetSheet(context)),
              ],
            ),
            const SizedBox(height: 18),
            KaasiCard(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Total value', style: ts(13, 600, c.muted)),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(hidden ? '••••' : store.money(store.assetsTotal), maxLines: 1, style: ts(34, 800, c.text, spacing: -1)),
                  ),
                  const SizedBox(height: 6),
                  Text('Counted in your net worth on Accounts.', style: ts(12, 500, c.muted)),
                ],
              ),
            ),
            if (store.assets.isEmpty)
              const _Empty()
            else
              for (final k in store.assetTypes)
                if (store.assets.any((a) => store.assetType(a.kind).id == k.id)) ...[
                  const SizedBox(height: 16),
                  SectionLabel(k.label),
                  const SizedBox(height: 8),
                  KaasiCard(
                    radius: 24,
                    padding: EdgeInsets.zero,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Column(children: [for (final a in store.assets.where((a) => store.assetType(a.kind).id == k.id)) AssetRow(asset: a)]),
                    ),
                  ),
                ],
          ],
        ),
      ),
    );
  }
}

/// One asset; tap to edit.
class AssetRow extends StatelessWidget {
  const AssetRow({super.key, required this.asset});
  final Asset asset;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final a = asset;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => showAssetSheet(context, asset: a),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              IconTile(icon: ms(store.assetType(a.kind).icon), swatch: c.swatch(store.assetType(a.kind).hue)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                    const SizedBox(height: 2),
                    Text('Value set ${DateFormat(a.updated.year == DateTime.now().year ? 'd MMM' : 'd MMM y').format(a.updated)}', style: ts(12, 500, c.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(store.hideAmounts ? '••••' : store.money(a.value), style: ts(15, 700, c.text)),
              const SizedBox(width: 6),
              AppIcon(ms('chevron_right'), size: 16, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      child: Column(
        children: [
          IconTile(icon: ms('real_estate_agent'), swatch: c.swatch(Hue.orange), size: 56, iconSize: 26, circle: true),
          const SizedBox(height: 14),
          Text('No assets yet', style: ts(16, 700, c.text)),
          const SizedBox(height: 4),
          Text('Add your home, vehicle, gold or investments to see your full net worth.', textAlign: TextAlign.center, style: ts(13, 500, c.muted, height: 1.4)),
          const SizedBox(height: 16),
          PillButton(label: 'Add asset', icon: ms('add'), height: 48, onTap: () => showAssetSheet(context)),
        ],
      ),
    );
  }
}
