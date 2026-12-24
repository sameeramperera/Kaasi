import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/subscription.dart';
import '../data/subscription_catalog.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';
import 'subscription_insights.dart';
import 'subscriptions_screen.dart';

/// "12.5k", for labels above bars.
String _short(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(v % 1000000 == 0 ? 0 : 1)}M';
  if (v >= 10000) return '${(v / 1000).toStringAsFixed(v % 1000 == 0 ? 0 : 1)}k';
  return NumberFormat('#,##0').format(v.round());
}

/// What subscriptions cost by month or year: paid so far, expected, and which cost most.
class SubscriptionAnalytics extends StatefulWidget {
  const SubscriptionAnalytics({super.key});

  @override
  State<SubscriptionAnalytics> createState() => _SubscriptionAnalyticsState();
}

class _SubscriptionAnalyticsState extends State<SubscriptionAnalytics> {
  bool _year = false;
  late DateTime _picked = () {
    final n = DateTime.now();
    return DateTime(n.year, n.month);
  }();

  /// First and last day of the month or year starting at [p].
  (DateTime, DateTime) _range(DateTime p) => _year ? (DateTime(p.year), DateTime(p.year, 12, 31)) : (p, DateTime(p.year, p.month + 1, 0));

  DateTime _shift(DateTime p, int n) => _year ? DateTime(p.year + n) : DateTime(p.year, p.month + n);

  String _label(DateTime p, {bool short = false}) => _year ? '${p.year}' : DateFormat(short ? 'MMM' : 'MMM yyyy').format(p);

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    final subs = store.subscriptions.where((x) => !x.recurring).toList();
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);

    double total(DateTime p) {
      final (a, b) = _range(p);
      return subs.fold(0, (s, x) => s + x.paymentsBetween(a, b).where((d) => !store.subscriptionSkipped(x, d)).length * x.price);
    }

    final (from, to) = _range(_picked);
    final rows = [
      for (final x in subs)
        if (x.paymentsBetween(from, to).where((d) => !store.subscriptionSkipped(x, d)).toList() case final days when days.isNotEmpty) (x, days.length * x.price, days.where((d) => store.subscriptionPaid(x, d)).length * x.price),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final estimate = rows.fold<double>(0, (s, r) => s + r.$2);
    final spent = rows.fold<double>(0, (s, r) => s + r.$3);
    final bars = [for (var i = -3; i <= 3; i++) _shift(_picked, i)];
    final values = [for (final b in bars) total(b)];
    final top = values.fold<double>(0, math.max);
    final ended = subs.where((x) => x.isEnded(today)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Average per month: ${amt(store.subscriptionsPerMonth(today))}', style: ts(13, 600, c.muted)),
        const SizedBox(height: 10),
        Segmented<bool>(
          options: const {false: 'Month', true: 'Year'},
          value: _year,
          onChanged: (v) => setState(() {
            _year = v;
            _picked = v ? DateTime(today.year) : DateTime(today.year, today.month);
          }),
        ),
        const SizedBox(height: 18),
        _Heading('Estimated spending', _label(_picked)),
        const SizedBox(height: 8),
        KaasiCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          radius: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _Figure(label: 'Paid so far', value: amt(spent), color: c.pos),
                  ),
                  _Figure(label: 'Estimated total', value: amt(estimate), end: true),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                height: 170,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < bars.length; i++)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _picked = bars[i]),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(store.hideAmounts ? '' : _short(values[i]), maxLines: 1, style: ts(11, 700, i == 3 ? c.text : c.muted)),
                              ),
                              const SizedBox(height: 4),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                margin: const EdgeInsets.symmetric(horizontal: 5),
                                height: top <= 0 ? 4 : math.max(4, 130 * values[i] / top),
                                decoration: BoxDecoration(color: i == 3 ? c.pos : c.border, borderRadius: BorderRadius.circular(8)),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < bars.length; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _picked = bars[i]),
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(color: i == 3 ? c.pos : Colors.transparent, borderRadius: BorderRadius.circular(20)),
                            child: Text(_label(bars[i], short: true), maxLines: 1, style: ts(11, 700, i == 3 ? Colors.white : c.muted)),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        _Heading('Top estimated spending', _label(_picked)),
        const SizedBox(height: 8),
        KaasiCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          radius: 24,
          child: rows.isEmpty
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('Nothing renews in ${_label(_picked)}.', style: ts(13, 500, c.muted)),
                )
              : Column(
                  children: [for (final r in rows) _SpendBar(sub: r.$1, value: r.$2, top: rows.first.$2, label: amt(r.$2))],
                ),
        ),
        if (ended.isNotEmpty) ...[
          const SizedBox(height: 18),
          const SectionLabel('Ended'),
          const SizedBox(height: 8),
          KaasiCard(
            radius: 24,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(children: [for (final x in ended) SubRow(sub: x)]),
            ),
          ),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.period);
  final String title;
  final String period;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Expanded(child: Text(title, style: ts(17, 800, c.text))),
          Text(period, style: ts(13, 600, c.muted)),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, this.color, this.end = false});
  final String label;
  final String value;
  final Color? color;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: ts(12, 600, c.muted)),
        const SizedBox(height: 2),
        Text(value, maxLines: 1, style: ts(18, 800, color ?? c.text, spacing: -0.3)),
      ],
    );
  }
}

/// A logo and a bar as long as the cost; tap for that subscription.
class _SpendBar extends StatelessWidget {
  const _SpendBar({required this.sub, required this.value, required this.top, required this.label});
  final Subscription sub;
  final double value;
  final double top;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final svc = subService(sub.service);
    var color = svc?.color ?? c.swatch(sub.hue).fg;
    // A black brand bar would vanish on a dark card.
    if (c.isDark && color.computeLuminance() < 0.03) color = const Color(0xFF555560);
    final ink = color.computeLuminance() > 0.6 ? const Color(0xFF111111) : Colors.white;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => openSubscriptionInsights(context, sub),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            SubIcon(sub, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final w = math.max(box.maxWidth * (top <= 0 ? 0 : value / top), 4.0);
                  final inside = w > 86;
                  return Row(
                    children: [
                      Container(
                        width: w,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
                        child: inside ? Text(label, maxLines: 1, overflow: TextOverflow.clip, style: ts(12, 800, ink)) : null,
                      ),
                      if (!inside) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 700, c.text)),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
