import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart' show AccountRow, showLoanSheet;

/// Money you lent and money you borrowed: who owes you, whom you owe, and what is settled.
class LendBorrowScreen extends StatelessWidget {
  const LendBorrowScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(child: Text('Lend & borrow', style: ts(26, 800, c.text, spacing: -0.6))),
              ],
            ),
            const SizedBox(height: 16),
            const LendBorrowBody(),
          ],
        ),
      ),
    );
  }
}

/// The totals, the add buttons and the lists. Shared by the phone and the web page.
class LendBorrowBody extends StatelessWidget {
  const LendBorrowBody({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final loans = store.accounts.where((a) => a.isLoan && !a.archived).toList();
    final owedToYou = loans.where((a) => a.balance > 0).toList();
    final youOwe = loans.where((a) => a.balance < 0).toList();
    final settled = store.accounts.where((a) => a.isLoan && a.archived).toList();
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    final totalIn = owedToYou.fold<double>(0, (t, a) => t + a.balance);
    final totalOut = youOwe.fold<double>(0, (t, a) => t - a.balance);

    Widget action(String icon, String label, Swatch sw, VoidCallback onTap) => Expanded(
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: SizedBox(
            height: 78,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTile(icon: icon, swatch: sw, size: 34, iconSize: 18, radius: 12),
                const SizedBox(height: 8),
                Text(label, style: ts(13, 700, c.text)),
              ],
            ),
          ),
        ),
      ),
    );

    Widget section(String title, List<Account> items, {bool faded = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(4, 18, 0, 8), child: SectionLabel(title)),
        Opacity(
          opacity: faded ? 0.6 : 1,
          child: KaasiCard(
            radius: 24,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(children: [for (final a in items) AccountRow(account: a)]),
              ),
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaasiCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: IntrinsicHeight(
            child: Row(
              children: [
                Expanded(
                  child: _Total(label: 'Owed to you', value: amt(totalIn), color: c.pos),
                ),
                Container(width: 1, color: c.border, margin: const EdgeInsets.symmetric(horizontal: 16)),
                Expanded(
                  child: _Total(label: 'You owe', value: amt(totalOut), color: c.warn),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            action(ms('north_east'), 'I lent', c.swatch(Hue.green), () => showLoanSheet(context)),
            const SizedBox(width: 10),
            action(ms('south_west'), 'I borrowed', c.swatch(Hue.pink), () => showLoanSheet(context, lent: false)),
          ],
        ),
        if (loans.isEmpty && settled.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            child: Column(
              children: [
                IconTile(icon: ms('handshake'), swatch: c.swatch(Hue.green), size: 56, iconSize: 26, circle: true),
                const SizedBox(height: 14),
                Text('Nothing lent or borrowed', style: ts(16, 700, c.text)),
                const SizedBox(height: 4),
                Text(
                  'Add money you lent to someone, or borrowed from them, and record each payment back.',
                  textAlign: TextAlign.center,
                  style: ts(13, 500, c.muted, height: 1.4),
                ),
              ],
            ),
          ),
        if (owedToYou.isNotEmpty) section('Owed to you', owedToYou),
        if (youOwe.isNotEmpty) section('You owe', youOwe),
        if (settled.isNotEmpty) section('Settled', settled, faded: true),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: ts(13, 600, context.c.muted)),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(value, maxLines: 1, style: ts(22, 800, color, spacing: -0.5)),
      ),
    ],
  );
}
