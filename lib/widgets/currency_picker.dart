import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

/// The currency's flag, or its symbol for one shared by many countries.
class CurrencyBadge extends StatelessWidget {
  const CurrencyBadge(this.currency, {super.key, this.size = 40});
  final Currency currency;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final flag = currency.flag;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.surface2,
        border: Border.all(color: c.border),
      ),
      child: ClipOval(
        child: flag != null
            ? SvgPicture.asset(flag, width: size, height: size, fit: BoxFit.cover, excludeFromSemantics: true)
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: FittedBox(child: Text(currency.symbol, style: ts(14, 800, c.text))),
                ),
              ),
      ),
    );
  }
}

/// A rounded search box for currencies.
class CurrencySearch extends StatelessWidget {
  const CurrencySearch({super.key, required this.onChanged, this.autofocus = false});
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          AppIcon(ms('search'), size: 18, color: c.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              autofocus: autofocus,
              onChanged: onChanged,
              style: ts(15, 500, c.text),
              decoration: InputDecoration(border: InputBorder.none, hintText: 'Search country or currency', hintStyle: ts(15, 500, c.muted)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Currencies matching [query], the phone's own one first.
List<Currency> findCurrencies(String query) {
  final local = KaasiStore.localCurrency();
  final list = currencies.where((x) => x.matches(query)).toList();
  final i = list.indexWhere((x) => x.code == local);
  if (i > 0) list.insert(0, list.removeAt(i));
  return list;
}

/// Opens the currency list and sets the one picked.
void pickCurrency(BuildContext context) {
  final store = context.read<KaasiStore>();
  var query = '';
  showKaasiSheet(context, (ctx) {
    final c = ctx.c;
    final media = MediaQuery.of(ctx);
    final height = math.min(520.0, (media.size.height - media.viewInsets.bottom) * 0.55);
    return StatefulBuilder(
      builder: (ctx, set) {
        final list = findCurrencies(query);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Currency', style: ts(19, 800, c.text)),
            const SizedBox(height: 12),
            CurrencySearch(onChanged: (v) => set(() => query = v)),
            const SizedBox(height: 6),
            SizedBox(
              height: height,
              child: list.isEmpty
                  ? Center(child: Text('No currency matches', style: ts(14, 500, c.muted)))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final x = list[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                          leading: CurrencyBadge(x),
                          title: Text(x.name, style: ts(15, 700, c.text)),
                          subtitle: Text('${x.code} · ${x.symbol}', style: ts(12, 500, c.muted)),
                          trailing: store.currencyCode == x.code ? AppIcon(ms('check'), color: c.link) : null,
                          onTap: () {
                            store.setCurrency(x.code);
                            Navigator.of(ctx).pop();
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  });
}
