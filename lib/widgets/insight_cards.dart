import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/insights.dart';
import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import 'app_icon.dart';
import 'common.dart';

String _amt(KaasiStore s, double v) => s.hideAmounts ? '••••' : s.moneyRound(v);

String _pct(double v) => '${(v * 100).round()}%';

class _Title extends StatelessWidget {
  const _Title(this.icon, this.hue, this.title, this.sub, {this.trailing});
  final String icon;
  final Hue hue;
  final String title;
  final String sub;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Row(
      children: [
        IconTile(icon: ms(icon), swatch: c.swatch(hue), size: 38, iconSize: 20, circle: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: ts(16, 800, c.text)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

/// A bar split into coloured parts by [parts] (weight, colour).
class _Split extends StatelessWidget {
  const _Split(this.parts);
  final List<(double, Color)> parts;

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final p in parts)
        if (p.$1 > 0) p,
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: Row(
          // Without stretch the coloured boxes have no height.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < shown.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                flex: (shown[i].$1 * 1000).round().clamp(1, 1 << 30),
                child: ColoredBox(color: shown[i].$2),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Spendable ──

class SpendableCard extends StatelessWidget {
  const SpendableCard({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final s = spendable(store, DateTime.now());
    final until = s.toPayday ? 'Until payday, ${DateFormat('d MMM').format(s.until)}' : 'Until the end of the month';
    final hasSavings = store.moneyAccounts.any((a) => a.savings);
    final billColor = c.link, essColor = c.warn, saveColor = c.swatch(Hue.teal).fg, bufColor = c.muted;

    Widget line(String label, double v, Color? dot, {String? note}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (dot != null) ...[
            Container(
              margin: const EdgeInsets.only(top: 6, right: 8),
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: ts(14, 600, c.text)),
                if (note != null) Text(note, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(11, 500, c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(dot == null ? _amt(store, v) : _amt(store, -v), style: ts(14, 700, c.text)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title(
          'savings',
          Hue.green,
          'Spendable',
          until,
          trailing: RoundIconButton(icon: ms('tune'), label: 'Spendable settings', size: 40, onTap: () => showKaasiSheet<void>(context, (_) => const _SpendableSettings())),
        ),
        const SizedBox(height: 14),
        Text(_amt(store, s.amount), style: ts(32, 800, s.amount > 0 ? c.pos : c.warn, spacing: -0.8)),
        const SizedBox(height: 2),
        Text(
          s.amount > 0
              ? 'About ${_amt(store, s.perDay)} a day for ${s.days} ${s.days == 1 ? 'day' : 'days'}'
              : 'Short by ${_amt(store, s.short)} before your bills, essentials and savings are covered',
          style: ts(13, 600, c.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
        _Split([(s.billTotal, billColor), (s.essentials, essColor), (s.savings, saveColor), (s.buffer, bufColor), (s.amount, c.pos)]),
        const SizedBox(height: 10),
        line('In your accounts', s.cash, null, note: 'Bank, cash and wallets; not savings or credit cards'),
        line(
          'Bills due',
          s.billTotal,
          billColor,
          note: s.bills.isEmpty ? 'None before then' : s.bills.take(3).map((b) => b.label).join(', ') + (s.bills.length > 3 ? ' and ${s.bills.length - 3} more' : ''),
        ),
        line('Essentials', s.essentials, essColor, note: s.essentialsPending ? 'Estimated once you have 3 weeks of entries' : 'Your usual spending on them for ${s.days} days'),
        if (store.savingsGoal > 0)
          line(
            'Savings goal',
            s.savings,
            saveColor,
            note: !hasSavings
                ? 'Mark an account as savings in Accounts to track it'
                : '${_amt(store, s.savedThisMonth.clamp(0, double.infinity))} of ${_amt(store, store.savingsGoal)} moved to savings this month',
          ),
        if (store.safetyBuffer > 0) line('Safety buffer', s.buffer, bufColor),
        if (store.savingsGoal == 0 && store.safetyBuffer == 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: GestureDetector(
              onTap: () => showKaasiSheet<void>(context, (_) => const _SpendableSettings()),
              child: Text('Add a savings goal or a safety buffer', style: ts(13, 700, c.link)),
            ),
          ),
      ],
    );
  }
}

class _SpendableSettings extends StatefulWidget {
  const _SpendableSettings();

  @override
  State<_SpendableSettings> createState() => _SpendableSettingsState();
}

class _SpendableSettingsState extends State<_SpendableSettings> {
  late final store = context.read<KaasiStore>();
  late int _payday = store.payday;
  late final Set<String> _ess = {...store.essentialCategories};
  late final _goal = TextEditingController(text: _plain(store.savingsGoal));
  late final _buffer = TextEditingController(text: _plain(store.safetyBuffer));

  static String _plain(double v) => v == 0 ? '' : groupDigits(plainAmount(v));

  @override
  void dispose() {
    _goal.dispose();
    _buffer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget label(String t, [String? sub]) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t, style: ts(12, 700, c.muted)),
          if (sub != null) Text(sub, style: ts(12, 500, c.muted)),
        ],
      ),
    );
    Widget money(TextEditingController ctl, String hint) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.border),
      ),
      child: TextField(
        controller: ctl,
        inputFormatters: [AmountInputFormatter()],
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: ts(17, 700, c.text),
        decoration: InputDecoration(
          border: InputBorder.none,
          prefixText: '${store.currency.symbol} ',
          prefixStyle: ts(15, 600, c.muted),
          hintText: hint,
          hintStyle: ts(15, 500, c.muted),
        ),
      ),
    );
    final found = foundPayday(store, DateTime.now());

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Spendable settings', style: ts(19, 800, c.text)),
        label('RUNS UNTIL'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipPill(
              label: found == null ? 'Payday (none found yet)' : 'Payday (${DateFormat('d MMM').format(found)})',
              selected: _payday == 0,
              onTap: () => setState(() => _payday = 0),
            ),
            ChoiceChipPill(label: 'End of month', selected: _payday == -1, onTap: () => setState(() => _payday = -1)),
            ChoiceChipPill(label: _payday > 0 ? 'Day $_payday' : 'A set day', selected: _payday > 0, onTap: () => setState(() => _payday = _payday > 0 ? _payday : 25)),
          ],
        ),
        if (_payday > 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Text('Paid on day', style: ts(14, 600, c.text)),
                const Spacer(),
                IconButton(
                  onPressed: _payday > 1 ? () => setState(() => _payday--) : null,
                  icon: AppIcon(ms('chevron_left'), size: 20, color: c.text),
                ),
                SizedBox(
                  width: 36,
                  child: Text('$_payday', textAlign: TextAlign.center, style: ts(17, 800, c.text)),
                ),
                IconButton(
                  onPressed: _payday < 31 ? () => setState(() => _payday++) : null,
                  icon: AppIcon(ms('chevron_right'), size: 20, color: c.text),
                ),
              ],
            ),
          ),
        label('SAVINGS GOAL EACH MONTH', 'Money you move into a savings account counts towards it.'),
        money(_goal, 'None'),
        label('SAFETY BUFFER', 'An amount you never want to go below.'),
        money(_buffer, 'None'),
        label('ESSENTIALS', 'Your usual spending on these is kept aside.'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final cat in store.categoriesFor(income: false))
              ChoiceChipPill(label: cat.name, selected: _ess.contains(cat.id), onTap: () => setState(() => _ess.contains(cat.id) ? _ess.remove(cat.id) : _ess.add(cat.id))),
          ],
        ),
        const SizedBox(height: 20),
        PillButton(
          label: 'Save',
          onTap: () {
            store.setSpendable(payday: _payday, savingsGoal: parseAmount(_goal.text) ?? 0, buffer: parseAmount(_buffer.text) ?? 0, essentials: _ess);
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}

// ── Spending fingerprint ──

class SpendingFingerprintCard extends StatefulWidget {
  const SpendingFingerprintCard({super.key});

  @override
  State<SpendingFingerprintCard> createState() => _SpendingFingerprintCardState();
}

class _SpendingFingerprintCardState extends State<SpendingFingerprintCard> {
  int _days = 30;

  static String _paidBy(AccountGroup g) => switch (g) {
    AccountGroup.bank => 'Bank',
    AccountGroup.cash => 'Cash or wallet',
    AccountGroup.credit => 'Credit card',
    AccountGroup.loans => 'Loans',
  };

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final f = spendingFingerprint(store, DateTime.now(), days: _days, money: (v) => _amt(store, v));
    final ink = c.swatch(Hue.purple).fg;
    final title = _Title('fingerprint', Hue.purple, 'Spending fingerprint', f == null ? 'Last $_days days' : 'Last $_days days, ${f.count} purchases');
    final period = SizedBox(
      width: 104,
      child: Segmented<int>(options: const {30: '30d', 90: '90d'}, value: _days, height: 36, fontSize: 12, onChanged: (v) => setState(() => _days = v)),
    );
    if (f == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text('Add a few more purchases to see your fingerprint.', style: ts(14, 500, c.muted))),
              const SizedBox(width: 8),
              period,
            ],
          ),
        ],
      );
    }

    Widget stat(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: ts(12, 500, c.muted)),
        const SizedBox(height: 2),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(17, 800, c.text)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: Text(f.type.label, style: ts(21, 800, c.text, spacing: -0.3))),
            const SizedBox(width: 8),
            period,
          ],
        ),
        const SizedBox(height: 2),
        Text(f.why, style: ts(13, 500, c.muted, height: 1.35)),
        const SizedBox(height: 12),
        _Split([(f.mix.$1, ink), (f.mix.$2, Color.lerp(ink, c.track, 0.45)!), (f.mix.$3, Color.lerp(ink, c.track, 0.75)!)]),
        const SizedBox(height: 6),
        Text('Small ${_pct(f.mix.$1)} · Medium ${_pct(f.mix.$2)} · Large ${_pct(f.mix.$3)}', style: ts(12, 600, c.muted)),
        Text('Small is under ${_amt(store, f.smallBelow)}, large is over ${_amt(store, f.largeAbove)}', style: ts(11, 500, c.muted)),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1, color: c.border),
        ),
        Row(
          children: [
            Expanded(child: stat('Typical purchase', _amt(store, f.typical))),
            const SizedBox(width: 12),
            Expanded(child: stat('Average purchase', _amt(store, f.average))),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: stat('Goes to regular bills', _pct(f.recurring))),
            const SizedBox(width: 12),
            Expanded(child: stat('Mostly paid by', f.payment == null ? '—' : '${_paidBy(f.payment!)} · ${_pct(f.paymentShare)}')),
          ],
        ),
        if (f.places.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: c.border),
          ),
          Text('Favourite places', style: ts(12, 700, c.muted)),
          const SizedBox(height: 4),
          for (final p in f.places)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: p.$1, style: ts(14, 600, c.text)),
                          TextSpan(text: '  ${p.$2}×', style: ts(12, 600, c.muted)),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(_amt(store, p.$3), style: ts(14, 700, c.text)),
                ],
              ),
            ),
        ],
        for (final n in f.notes)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(ms('lightbulb'), size: 18, color: ink),
                const SizedBox(width: 8),
                Expanded(child: Text(n, style: ts(13, 600, c.text, height: 1.35))),
              ],
            ),
          ),
      ],
    );
  }
}
