import 'dart:math' as math;

import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../data/subscription.dart';
import '../data/subscription_catalog.dart';
import '../platform/platform.dart';
import '../services/phone_system.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/date_sheet.dart';
import '../widgets/layout.dart';
import '../widgets/own_icon_sheet.dart';
import 'accounts_screen.dart' show BigAmountField;
import 'new_category_sheet.dart' show showNewCategorySheet;
import 'settings_screen.dart' show KaasiSwitch;
import 'subscription_analytics.dart';
import 'subscription_payment_sheet.dart';
import 'subscription_insights.dart';

DateTime _today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// "Today", "Tomorrow", "In 5 days".
String dueLabel(DateTime day) {
  final d = day.difference(_today()).inDays;
  return switch (d) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'In $d days',
  };
}

/// A page on the phone, a dialog on a wide screen.
Future<T?> _openPage<T>(BuildContext context, Widget child) {
  if (isDesktop(context)) return showKaasiSheet<T>(context, (_) => child);
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [child]),
        ),
      ),
    ),
  );
}

/// A new one starts by picking the service.
Future<void> openSubscriptionEditor(BuildContext context, {Subscription? sub}) async {
  if (sub != null) return _openPage<void>(context, SubscriptionEditor(sub: sub));
  final pick = await _openPage<_Pick>(context, const ServicePicker());
  if (pick == null || !context.mounted) return;
  await _openPage<void>(context, SubscriptionEditor(service: pick.service));
}

/// A new bill skips the service picker.
Future<void> openRecurringEditor(BuildContext context, {Subscription? sub}) => _openPage<void>(context, SubscriptionEditor(sub: sub, recurring: true));

/// What the picker returns; a null [service] is a custom one.
class _Pick {
  const _Pick(this.service);
  final SubService? service;
}

/// A service's logo on its own colour.
class BrandTile extends StatelessWidget {
  const BrandTile(this.service, {super.key, this.size = 42});
  final SubService service;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final fg = service.lightBg ? const Color(0xFF111111) : Colors.white;
    final dim = c.isDark && service.color.computeLuminance() < 0.03;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: service.color,
        border: dim ? Border.all(color: c.border) : null,
      ),
      alignment: Alignment.center,
      child: service.logo != null
          ? SvgPicture.asset(
              service.logo!,
              width: size * 0.5,
              height: size * 0.5,
              colorFilter: ColorFilter.mode(fg, BlendMode.srcIn),
              excludeFromSemantics: true,
            )
          : AppIcon(ms(service.symbol!), size: size * 0.52, color: fg),
    );
  }
}

class SubIcon extends StatelessWidget {
  const SubIcon(this.sub, {super.key, this.size = 42});
  final Subscription sub;
  final double size;

  @override
  Widget build(BuildContext context) {
    final svc = subService(sub.service);
    if (svc != null) return BrandTile(svc, size: size);
    return IconTile(icon: ms(sub.icon), swatch: context.c.swatch(sub.hue), size: size, iconSize: size * 0.48, circle: true);
  }
}

/// Popular services by group.
class ServicePicker extends StatelessWidget {
  const ServicePicker({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _ServiceGrid(width: box.maxWidth));
}

class _ServiceGrid extends StatefulWidget {
  const _ServiceGrid({required this.width});
  final double width;

  @override
  State<_ServiceGrid> createState() => _ServiceGridState();
}

class _ServiceGridState extends State<_ServiceGrid> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final q = _search.text.trim().toLowerCase();
    final hits = subCatalog.where((x) => q.isEmpty || x.name.toLowerCase().contains(q)).toList();
    void pick(SubService s) => Navigator.of(context).pop(_Pick(s));
    // Columns fill the whole width.
    final cols = math.max(3, (widget.width / 84).floor());
    final cell = widget.width / cols;
    Widget tile(String name, Widget icon, VoidCallback onTap) => SizedBox(
      width: cell,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          child: Column(
            children: [
              icon,
              const SizedBox(height: 6),
              Text(name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: ts(12, 600, c.text, height: 1.2)),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (!isDesktop(context)) ...[
              RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text('Add subscription', style: ts(isDesktop(context) ? 19 : 26, 800, c.text, spacing: -0.4))),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              AppIcon(ms('search'), size: 20, color: c.muted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: ts(15, 600, c.text),
                  decoration: InputDecoration(border: InputBorder.none, isDense: true, hintText: 'Search services', hintStyle: ts(15, 500, c.muted)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final g in subGroups)
          if (hits.any((x) => x.group == g)) ...[
            const SizedBox(height: 10),
            SectionLabel(g),
            const SizedBox(height: 4),
            Wrap(children: [for (final x in hits.where((x) => x.group == g)) tile(x.name, BrandTile(x, size: 48), () => pick(x))]),
          ],
        if (hits.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text('Not in the list.', textAlign: TextAlign.center, style: ts(13, 500, c.muted)),
          ),
      ],
    );
  }
}

/// Writes this month's payment as an expense, or shows it was. One not due yet can be paid early.
class PayButton extends StatelessWidget {
  const PayButton({super.key, required this.sub, required this.day});
  final Subscription sub;
  final DateTime day;

  /// Within this many days of a payment it is due, not early.
  static const soonDays = 3;

  /// The payment to offer: one this month, the first not yet written first; null when none.
  static DateTime? dayFor(KaasiStore store, Subscription sub, DateTime today) {
    final days = sub.paymentsInMonth(today);
    return days.where((d) => !store.subscriptionPaid(sub, d) && !store.subscriptionSkipped(sub, d)).firstOrNull ?? days.lastOrNull;
  }

  static bool isThisMonth(DateTime day, DateTime today) => day.year == today.year && day.month == today.month;

  static bool isDueSoon(DateTime day, DateTime today) => day.difference(today).inDays <= soonDays;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final done = store.subscriptionPaid(sub, day);
    final early = !done && !isDueSoon(day, _today());
    final month = DateFormat('MMM').format(day);
    final skipped = store.subscriptionSkipped(sub, day);
    if (skipped) {
      return Material(
        color: c.surface2,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            store.unskipSubscription(sub, day);
            showToast(context, '$month is due again.');
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(ms('undo'), size: 16, color: c.muted),
                const SizedBox(width: 4),
                Text('$month skipped · Undo', style: ts(12, 700, c.muted)),
              ],
            ),
          ),
        ),
      );
    }
    final pill = Semantics(
      button: !done,
      child: Material(
        color: done ? c.posTint : c.accentTint,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: done ? null : () => markSubscriptionPaid(context, sub, day),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppIcon(ms(done ? 'check' : (early ? 'schedule' : 'add')), size: 16, color: done ? c.pos : c.link),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    done ? '$month paid' : (early ? 'Pay early' : 'Mark $month as paid'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12, 700, done ? c.pos : c.link),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (done) return pill;
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        pill,
        Material(
          color: c.surface2,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () {
              store.skipSubscription(sub, day);
              showToast(context, '$month skipped. It won\'t be due or counted.', onUndo: () => store.unskipSubscription(sub, day));
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              child: Text('Skip $month', style: ts(12, 700, c.muted)),
            ),
          ),
        ),
      ],
    );
  }
}

enum SubsView { bubbles, calendar, analytics }

/// Rent, insurance, bills: what you have to keep paying. Kept apart from Subscriptions.
class RecurringScreen extends StatelessWidget {
  const RecurringScreen({super.key});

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
                Expanded(child: Text('Bills', style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(icon: ms('add'), label: 'Add bill', onTap: () => openRecurringEditor(context)),
              ],
            ),
            const SizedBox(height: 16),
            const RecurringBody(),
          ],
        ),
      ),
    );
  }
}

/// The month's totals, then every bill with the next one to pay first.
class RecurringBody extends StatelessWidget {
  const RecurringBody({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final today = _today();
    final all = store.subscriptions.where((x) => x.recurring).toList();
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    if (all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
        child: Column(
          children: [
            IconTile(icon: ms('receipt_long'), swatch: c.swatch(Hue.blue), size: 56, iconSize: 26, circle: true),
            const SizedBox(height: 14),
            Text('No bills yet', style: ts(16, 700, c.text)),
            const SizedBox(height: 4),
            Text(
              'Add rent, insurance or electricity, and see what is due and when. Services you can cancel, like Netflix, go under Subscriptions.',
              textAlign: TextAlign.center,
              style: ts(13, 500, c.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            PillButton(label: 'Add bill', icon: ms('add'), height: 48, onTap: () => openRecurringEditor(context)),
          ],
        ),
      );
    }
    final month = store.subscriptionsThisMonth(today, recurring: true);
    final perMonth = store.subscriptionsPerMonth(today, recurring: true);
    final far = DateTime(9999);
    final active = all.where((x) => !x.isEnded(today)).toList()
      ..sort((a, b) => (store.subscriptionNextDue(a, today) ?? far).compareTo(store.subscriptionNextDue(b, today) ?? far));
    final ended = all.where((x) => x.isEnded(today)).toList();
    Widget list(List<Subscription> items) => KaasiCard(
      radius: 24,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) Divider(height: 1, color: c.border), SubRow(sub: items[i])],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaasiCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Per month', style: ts(13, 600, c.muted)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(amt(perMonth), maxLines: 1, style: ts(28, 800, c.text, spacing: -0.8)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${active.length} active', style: ts(13, 600, c.muted)),
                ],
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: c.border),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MonthPart(label: 'Paid in ${DateFormat('MMMM').format(today)}', value: amt(month.paid), color: c.pos),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MonthPart(label: 'Still to pay', value: amt(month.pending), color: month.pending > 0 ? c.warn : c.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        list(active),
        if (ended.isNotEmpty) ...[const SizedBox(height: 18), const SectionLabel('Finished'), const SizedBox(height: 8), list(ended)],
      ],
    );
  }
}

class SubscriptionsScreen extends StatelessWidget {
  const SubscriptionsScreen({super.key});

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
                Expanded(child: Text('Subscriptions', style: ts(26, 800, c.text, spacing: -0.6))),
                RoundIconButton(icon: ms('add'), label: 'Add subscription', onTap: () => openSubscriptionEditor(context)),
              ],
            ),
            const SizedBox(height: 16),
            const SubscriptionsBody(),
          ],
        ),
      ),
    );
  }
}

/// The totals, then bubbles, calendar or list. Shared by the phone and the web page.
class SubscriptionsBody extends StatefulWidget {
  const SubscriptionsBody({super.key});

  @override
  State<SubscriptionsBody> createState() => _SubscriptionsBodyState();
}

class _SubscriptionsBodyState extends State<SubscriptionsBody> {
  SubsView _view = SubsView.bubbles;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final today = _today();
    final active = store.activeSubscriptions(today);
    final perMonth = store.subscriptionsPerMonth(today);
    final month = store.subscriptionsThisMonth(today);
    String amt(double v) => store.hideAmounts ? '••••' : store.money(v);
    if (!store.subscriptions.any((x) => !x.recurring)) return const SubsEmpty();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaasiCard(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Per month', style: ts(13, 600, c.muted)),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(amt(perMonth), maxLines: 1, style: ts(28, 800, c.text, spacing: -0.8)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text('${active.length} active', style: ts(13, 600, c.muted)),
                ],
              ),
              const SizedBox(height: 14),
              Container(height: 1, color: c.border),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MonthPart(label: 'Paid in ${DateFormat('MMMM').format(today)}', value: amt(month.paid), color: c.pos),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MonthPart(label: 'Still to pay', value: amt(month.pending), color: month.pending > 0 ? c.warn : c.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Segmented<SubsView>(
          options: const {SubsView.bubbles: 'Bubbles', SubsView.calendar: 'Calendar', SubsView.analytics: 'Analytics'},
          value: _view,
          onChanged: (v) => setState(() => _view = v),
        ),
        const SizedBox(height: 14),
        switch (_view) {
          SubsView.bubbles => const _BubblesView(),
          SubsView.calendar => const _CalendarView(),
          SubsView.analytics => const SubscriptionAnalytics(),
        },
      ],
    );
  }
}

class _MonthPart extends StatelessWidget {
  const _MonthPart({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 600, c.muted)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, maxLines: 1, style: ts(17, 800, color)),
        ),
      ],
    );
  }
}

class SubsEmpty extends StatelessWidget {
  const SubsEmpty({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      child: Column(
        children: [
          IconTile(icon: ms('autorenew'), swatch: c.swatch(Hue.pink), size: 56, iconSize: 26, circle: true),
          const SizedBox(height: 14),
          Text('No subscriptions yet', style: ts(16, 700, c.text)),
          const SizedBox(height: 4),
          Text(
            'Add streaming, music, cloud storage, the gym… and see what they cost you each month and when each one renews.',
            textAlign: TextAlign.center,
            style: ts(13, 500, c.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          PillButton(label: 'Add subscription', icon: ms('add'), height: 48, onTap: () => openSubscriptionEditor(context)),
        ],
      ),
    );
  }
}

/// One row: icon, name, cycle and when it is next paid.
class SubRow extends StatelessWidget {
  const SubRow({super.key, required this.sub, this.day});
  final Subscription sub;

  /// The payment shown; the next one when null.
  final DateTime? day;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final today = _today();
    final next = day ?? sub.nextPayment(today);
    final soon = next != null && next.difference(today).inDays <= 2;
    // Calendar rows pay their own day; list rows this month's.
    final payDay = day != null ? (PayButton.isThisMonth(day!, today) ? day : null) : PayButton.dayFor(store, sub, today);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => sub.recurring ? openRecurringEditor(context, sub: sub) : openSubscriptionEditor(context, sub: sub),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SubIcon(sub),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sub.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                        const SizedBox(height: 2),
                        Text(
                          next == null ? 'Ended' : '${DateFormat('d MMM').format(next)} · ${sub.cycle.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(12, 500, c.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(store.hideAmounts ? '••••' : store.money(sub.price), style: ts(15, 700, c.text)),
                      if (next != null && store.subscriptionPaid(sub, next)) ...[
                        const SizedBox(height: 2),
                        Text('Paid', style: ts(12, 800, c.pos)),
                      ] else if (next != null) ...[
                        const SizedBox(height: 2),
                        Text(dueLabel(next), style: ts(12, 700, soon ? c.warn : c.muted)),
                      ],
                    ],
                  ),
                ],
              ),
              if (payDay != null)
                Padding(
                  padding: const EdgeInsets.only(left: 54, top: 8),
                  child: PayButton(sub: sub, day: payDay),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Each subscription a glass bubble sized by what it costs a month, drifting slowly.
class _BubblesView extends StatelessWidget {
  const _BubblesView();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final today = _today();
    final subs = store.activeSubscriptions(today);
    if (subs.isEmpty) return const SizedBox.shrink();
    final next = [for (final x in subs) (x, store.subscriptionNextDue(x, today))].where((p) => p.$2 != null).toList()..sort((a, b) => a.$2!.compareTo(b.$2!));
    final nextPay = next.isNotEmpty && PayButton.isThisMonth(next.first.$2!, today) ? next.first.$2 : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final area = Size(box.maxWidth, math.min(420, box.maxWidth * 1.05));
            final most = subs.first.monthlyCost;
            // Area follows cost; the biggest bubble takes about a third of the width.
            final biggest = area.width * 0.19;
            final radii = [for (final x in subs) math.max(36.0, biggest * math.sqrt(most <= 0 ? 1 : x.monthlyCost / most)) * (subs.length > 8 ? 0.8 : 1)];
            return _Floating(
              area: area,
              ids: [for (final x in subs) x.id],
              radii: radii,
              still: MediaQuery.disableAnimationsOf(context),
              children: [
                for (var i = 0; i < subs.length; i++) _Bubble(sub: subs[i], radius: radii[i], label: store.hideAmounts ? '••••' : store.money(subs[i].price)),
              ],
            );
          },
        ),
        if (next.isNotEmpty) ...[
          const SizedBox(height: 8),
          KaasiCard(
            padding: const EdgeInsets.all(14),
            radius: 22,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SubIcon(next.first.$1, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Next: ${next.first.$1.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, 700, c.text)),
                          const SizedBox(height: 2),
                          Text(
                            '${dueLabel(next.first.$2!)} · ${DateFormat('EEE d MMM').format(next.first.$2!)}',
                            style: ts(12, 700, next.first.$2!.difference(today).inDays <= 2 ? c.warn : c.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(store.hideAmounts ? '••••' : store.money(next.first.$1.price), style: ts(15, 800, c.text)),
                  ],
                ),
                if (nextPay != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 50, top: 8),
                    child: PayButton(sub: next.first.$1, day: nextPay),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Moves circles slowly; they bounce off the edges and each other.
class _Floating extends StatefulWidget {
  const _Floating({required this.area, required this.ids, required this.radii, required this.still, required this.children});
  final Size area;
  final List<String> ids;
  final List<double> radii;
  final bool still;
  final List<Widget> children;

  @override
  State<_Floating> createState() => _FloatingState();
}

class _FloatingState extends State<_Floating> with SingleTickerProviderStateMixin {
  static const _gap = 8.0, _speed = 9.0;
  late final Ticker _ticker = createTicker(_tick);
  final _moved = ValueNotifier(0);
  var _pos = <Offset>[], _vel = <Offset>[];
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _place();
    if (!widget.still) _ticker.start();
  }

  @override
  void didUpdateWidget(_Floating old) {
    super.didUpdateWidget(old);
    if (old.area != widget.area || old.ids.join() != widget.ids.join()) _place();
    if (widget.still && _ticker.isActive) _ticker.stop();
    if (!widget.still && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _moved.dispose();
    super.dispose();
  }

  /// Largest first, each as near the middle as it fits; each starts off in its own direction.
  void _place() {
    final radii = widget.radii, area = widget.area;
    final placed = <Offset>[];
    final centre = Offset(area.width / 2, area.height / 2);
    for (var i = 0; i < radii.length; i++) {
      final r = radii[i];
      Offset? spot;
      // An outward spiral; the first free point wins.
      for (var step = 0; step < 4000 && spot == null; step++) {
        final a = step * 0.35, d = step * 1.2;
        final p = centre + Offset(math.cos(a) * d, math.sin(a) * d * 0.8);
        final inside = p.dx - r >= 0 && p.dx + r <= area.width && p.dy - r >= 0 && p.dy + r <= area.height;
        final clear = [for (var j = 0; j < placed.length; j++) (p - placed[j]).distance >= r + radii[j] + _gap].every((x) => x);
        if (inside && clear) spot = p;
      }
      placed.add(spot ?? centre);
    }
    _pos = placed;
    _vel = [for (var i = 0; i < radii.length; i++) Offset.fromDirection(i * 2.4 + 0.7, _speed * (0.7 + (i % 3) * 0.2))];
    _moved.value++;
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    if (dt == 0) return;
    final r = widget.radii, w = widget.area.width, h = widget.area.height, n = math.min(r.length, _pos.length);
    for (var i = 0; i < n; i++) {
      var p = _pos[i] + _vel[i] * dt, v = _vel[i];
      if (p.dx - r[i] < 0 && v.dx < 0 || p.dx + r[i] > w && v.dx > 0) v = Offset(-v.dx, v.dy);
      if (p.dy - r[i] < 0 && v.dy < 0 || p.dy + r[i] > h && v.dy > 0) v = Offset(v.dx, -v.dy);
      p = Offset(p.dx.clamp(r[i], math.max(r[i], w - r[i])), p.dy.clamp(r[i], math.max(r[i], h - r[i])));
      _pos[i] = p;
      _vel[i] = v;
    }
    // Touching bubbles swap their speeds along the line between them and ease apart.
    for (var i = 0; i < n; i++) {
      for (var j = i + 1; j < n; j++) {
        final d = _pos[j] - _pos[i], dist = d.distance, min = r[i] + r[j] + _gap;
        if (dist >= min || dist == 0) continue;
        final u = d / dist, push = u * ((min - dist) / 2);
        _pos[i] -= push;
        _pos[j] += push;
        final a = _vel[i].dx * u.dx + _vel[i].dy * u.dy, b = _vel[j].dx * u.dx + _vel[j].dy * u.dy;
        if (a - b > 0) {
          _vel[i] += u * (b - a);
          _vel[j] += u * (a - b);
        }
      }
    }
    // Keep a gentle, steady pace.
    for (var i = 0; i < n; i++) {
      final s = _vel[i].distance;
      if (s > 0) _vel[i] = _vel[i] * ((s + (_speed - s) * 0.02) / s);
    }
    _moved.value++;
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.area.width,
    height: widget.area.height,
    child: Flow(delegate: _FloatFlow(this), clipBehavior: Clip.none, children: widget.children),
  );
}

class _FloatFlow extends FlowDelegate {
  _FloatFlow(this.s) : super(repaint: s._moved);
  final _FloatingState s;

  @override
  void paintChildren(FlowPaintingContext context) {
    final r = s.widget.radii;
    // Smallest on top, so none hides behind a big one.
    for (var i = 0; i < context.childCount && i < s._pos.length; i++) {
      context.paintChild(i, transform: Matrix4.translationValues(s._pos[i].dx - r[i], s._pos[i].dy - r[i], 0));
    }
  }

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.tight(Size.square(s.widget.radii[i] * 2));

  @override
  bool shouldRelayout(_FloatFlow old) => true;

  @override
  bool shouldRepaint(_FloatFlow old) => old.s != s;
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.sub, required this.radius, required this.label});
  final Subscription sub;
  final double radius;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final dark = c.isDark;
    final d = radius * 2;
    final disc = d * 0.4;
    final rim = dark ? Colors.white : Colors.black;
    return Semantics(
      button: true,
      label: '${sub.name}, $label, ${sub.cycle.label}',
      child: GestureDetector(
        onTap: () => openSubscriptionInsights(context, sub),
        child: PressScale(
          child: Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Lit from the middle, darker at the rim.
              gradient: RadialGradient(
                radius: 0.75,
                colors: dark
                    ? [const Color(0xFF232325), const Color(0xFF1A1A1C), const Color(0xFF141416)]
                    : [Colors.white, const Color(0xFFFBFBFD), const Color(0xFFF0F0F4)],
                stops: const [0, 0.7, 1],
              ),
              border: Border.all(color: rim.withValues(alpha: dark ? 0.07 : 0.05)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? 0.55 : 0.09),
                  blurRadius: radius * 0.45,
                  offset: Offset(0, radius * 0.12),
                ),
                BoxShadow(color: rim.withValues(alpha: dark ? 0.03 : 0.02), blurRadius: 2, spreadRadius: 1),
              ],
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _Disc(sub: sub, size: disc),
                SizedBox(height: radius * 0.08),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: radius * 0.24),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, maxLines: 1, style: ts((radius * 0.26).clamp(10, 13).toDouble(), 700, c.text)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The middle of a bubble: a brand logo on a round plate, or the subscription's own icon.
class _Disc extends StatelessWidget {
  const _Disc({required this.sub, required this.size});
  final Subscription sub;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final svc = subService(sub.service);
    if (svc == null) {
      // No plate: the photo alone, and a bigger icon or emoji.
      final icon = ms(sub.icon);
      if (icon.startsWith(imageIcon)) return ClipOval(child: IconPicture(icon, size: size));
      return AppIcon(icon, size: size * 0.85, color: c.swatch(sub.hue).fg);
    }
    // White plate with the logo in its colour on dark; the brand's own plate on light.
    if (!c.isDark) return BrandTile(svc, size: size);
    final ink = svc.lightBg ? const Color(0xFF111111) : svc.color;
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
      alignment: Alignment.center,
      child: svc.logo != null
          ? SvgPicture.asset(
              svc.logo!,
              width: size * 0.56,
              height: size * 0.56,
              colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
              excludeFromSemantics: true,
            )
          : AppIcon(ms(svc.symbol!), size: size * 0.56, color: ink),
    );
  }
}

class _CalendarView extends StatefulWidget {
  const _CalendarView();

  @override
  State<_CalendarView> createState() => _CalendarViewState();
}

class _CalendarViewState extends State<_CalendarView> {
  late DateTime _month = DateTime(_today().year, _today().month);
  DateTime? _picked;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final today = _today();
    final last = DateTime(_month.year, _month.month + 1, 0);
    final pays = <DateTime, List<Subscription>>{};
    for (final x in store.subscriptions.where((x) => !x.recurring)) {
      for (final d in x.paymentsBetween(_month, last)) {
        pays.putIfAbsent(d, () => []).add(x);
      }
    }
    final lead = (_month.weekday - store.weekStart + 7) % 7;
    final cells = lead + last.day;
    final names = [for (var i = 0; i < 7; i++) DateFormat('E').format(DateTime(2024, 1, 1 + (store.weekStart - 1 + i) % 7))];
    final shown = [
      for (final e in pays.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        if (_picked == null || e.key == _picked)
          for (final x in e.value) (e.key, x),
    ];
    final total = shown.fold<double>(0, (s, p) => s + p.$2.price);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KaasiCard(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
          child: Column(
            children: [
              Row(
                children: [
                  RoundIconButton(
                    icon: ms('chevron_left'),
                    label: 'Previous month',
                    size: 40,
                    onTap: () => setState(() {
                      _month = DateTime(_month.year, _month.month - 1);
                      _picked = null;
                    }),
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        Text(DateFormat('MMMM yyyy').format(_month), style: ts(16, 800, c.text)),
                        if (_month.year == today.year && _month.month == today.month) Text('This month', style: ts(12, 500, c.muted)),
                      ],
                    ),
                  ),
                  RoundIconButton(
                    icon: ms('chevron_right'),
                    label: 'Next month',
                    size: 40,
                    onTap: () => setState(() {
                      _month = DateTime(_month.year, _month.month + 1);
                      _picked = null;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final n in names)
                    Expanded(
                      child: Text(n, textAlign: TextAlign.center, style: ts(12, 600, c.muted)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              GridView.count(
                crossAxisCount: 7,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 5,
                crossAxisSpacing: 5,
                childAspectRatio: 0.82,
                children: [
                  for (var i = 0; i < cells; i++)
                    if (i < lead)
                      const SizedBox.shrink()
                    else
                      _DayCell(
                        day: DateTime(_month.year, _month.month, i - lead + 1),
                        subs: pays[DateTime(_month.year, _month.month, i - lead + 1)] ?? const [],
                        today: today,
                        picked: _picked,
                        onTap: (d) => setState(() => _picked = _picked == d ? null : d),
                      ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        KaasiCard(
          radius: 24,
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    Expanded(child: Text(_picked == null ? 'Due this month' : 'Due ${DateFormat('EEE d MMM').format(_picked!)}', style: ts(15, 800, c.text))),
                    Text(store.hideAmounts ? '••••' : store.money(total), style: ts(15, 800, c.text)),
                  ],
                ),
              ),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text('Nothing renews then.', style: ts(13, 500, c.muted)),
                )
              else
                for (final p in shown) SubRow(sub: p.$2, day: p.$1),
            ],
          ),
        ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.subs, required this.today, required this.picked, required this.onTap});
  final DateTime day;
  final List<Subscription> subs;
  final DateTime today;
  final DateTime? picked;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final isToday = day == today, on = day == picked;
    return Material(
      color: on ? c.accentTint : (isToday ? c.posTint : c.surface2),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: on ? c.link : (isToday ? c.pos : c.border), width: on || isToday ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onTap(day),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('${day.day}', style: ts(13, isToday ? 800 : 600, c.text)),
            if (subs.isNotEmpty) ...[
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final x in subs.take(2)) Padding(padding: const EdgeInsets.symmetric(horizontal: 1), child: SubIcon(x, size: 16)),
                  if (subs.length > 2) Text('+${subs.length - 2}', style: ts(9, 800, c.muted)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OutlinePill extends StatelessWidget {
  const _OutlinePill({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: Colors.transparent,
      shape: StadiumBorder(side: BorderSide(color: c.link.withValues(alpha: 0.5), width: 1.2)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(ms('add'), size: 15, color: c.link),
              const SizedBox(width: 4),
              Text(label, style: ts(13, 700, c.link)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The custom service's icon; tap to set a picture.
class SubscriptionEditor extends StatefulWidget {
  const SubscriptionEditor({super.key, this.sub, this.service, this.recurring = false});
  final Subscription? sub;

  /// A bill (rent, insurance) rather than a subscription.
  final bool recurring;

  /// For a new one, picked from [subCatalog].
  final SubService? service;

  @override
  State<SubscriptionEditor> createState() => _SubscriptionEditorState();
}

class _SubscriptionEditorState extends State<SubscriptionEditor> {
  late final Subscription? _old = widget.sub;
  late final bool _rec = widget.recurring || (_old?.recurring ?? false);
  late String? _service = _old?.service ?? widget.service?.id;
  late final _name = TextEditingController(text: _old?.name ?? widget.service?.name ?? '');
  late final _price = TextEditingController(text: _old == null ? '' : groupDigits(plainAmount(_old.price)));
  late final _note = TextEditingController(text: _old?.note ?? '');
  late String _icon = _old?.icon ?? (widget.recurring ? 'receipt_long' : 'subscriptions');
  late Hue _hue = _old?.hue ?? (widget.recurring ? Hue.blue : Hue.pink);
  late Hue? _custom = _hue.isCustom ? _hue : null;
  late BillingCycle _cycle = _old?.cycle ?? BillingCycle.monthly;
  late DateTime _start = _old?.start ?? _today();
  late DateTime? _end = _old?.end;
  late DateTime? _trialEnd = _old?.trialEnd;
  late String? _category = _old?.categoryId ?? (widget.recurring ? 'bills' : 'recurring');
  late final _count = TextEditingController(text: _old?.end == null ? '' : _paymentsUpTo(_old!).toString());
  late String? _account = _old?.accountId;
  late bool _remind = _old?.remind ?? false;
  late int _remindDays = _old?.remindDays ?? 1;

  /// How many payments a recurring one has from its start to its end date.
  static int _paymentsUpTo(Subscription x) {
    var n = 1;
    while (n < 600 && !addCycles(x.start, x.cycle, n).isAfter(x.end!)) {
      n++;
    }
    return n;
  }

  /// The date of the last payment when a count is typed, null for no end.
  DateTime? _endFromCount() {
    final n = int.tryParse(_count.text.trim());
    return n == null || n < 1 ? null : addCycles(_start, _cycle, n - 1);
  }

  String _lastPaymentNote() {
    final e = _endFromCount();
    return e == null ? 'Leave empty if it never ends.' : 'The last one is on ${DateFormat('d MMM yyyy').format(e)}.';
  }

  @override
  void dispose() {
    _count.dispose();
    _name.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickPicture() async {
    final icon = await showOwnIconSheet(context, current: _icon, swatch: context.c.swatch(_hue), fallback: 'subscriptions');
    if (icon != null && mounted) setState(() => _icon = icon);
  }

  Future<void> _pickColour() async {
    final picked = await showColorPickerSheet(context, initial: (_custom ?? _hue).seed, icon: ms(_icon));
    if (picked != null && mounted) setState(() => _hue = _custom = Hue.custom(picked));
  }

  Future<DateTime?> _pickDate(DateTime initial, String title) =>
      showKaasiDatePicker(context, initial: initial, last: DateTime(_today().year + 10), title: title);

  Future<void> _setRemind(bool on) async {
    if (on && !isBrowser && !await PhoneSystem.askToNotify()) {
      if (!mounted) return;
      showToast(context, 'Kaasi needs permission to notify. Turn it on in Android settings, then try again.');
      PhoneSystem.openNotificationSettings();
      return;
    }
    setState(() => _remind = on);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final price = parseAmount(_price.text);
    final ok = _name.text.trim().isNotEmpty && price != null && price > 0;
    final firstPay = _trialEnd ?? _start;
    final firstRenewal = _trialEnd ?? addCycles(_start, _cycle, 1);
    final cats = store.categoriesFor(income: false);
    final chosen = store.category(_category);
    final main = chosen == null ? null : (chosen.parentId == null ? chosen : store.category(chosen.parentId));
    final subs = main == null ? const <Category>[] : store.subcategoriesOf(main.id);
    String date(DateTime d) => DateFormat('d MMM yyyy').format(d);

    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(t, style: ts(12, 700, c.muted)),
    );
    Widget box(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
    Widget line(String title, Widget trailing, {String? note}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, 700, c.text)),
                if (note != null) Text(note, style: ts(12, 500, c.muted)),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
    Widget dateButton(String text, VoidCallback onTap) => Material(
      color: c.surface2,
      shape: StadiumBorder(side: BorderSide(color: c.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(text, style: ts(14, 700, c.text)),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (!isDesktop(context)) ...[
              RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                _rec ? (_old == null ? 'New bill' : 'Edit bill') : (_old == null ? 'New subscription' : 'Edit subscription'),
                style: ts(isDesktop(context) ? 19 : 26, 800, c.text, spacing: -0.4),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if ((_rec ? null : subService(_service)) case final svc?)
          Row(
            children: [
              BrandTile(svc, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Text(svc.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(19, 800, c.text)),
              ),
              TextButton(
                onPressed: () async {
                  final pick = await _openPage<_Pick>(context, const ServicePicker());
                  if (pick == null || !mounted) return;
                  setState(() {
                    _service = pick.service?.id;
                    _name.text = pick.service?.name ?? '';
                  });
                },
                child: Text('Change', style: ts(14, 700, c.link)),
              ),
            ],
          )
        else ...[
          Row(
            children: [
              EditableIcon(icon: _icon, swatch: c.swatch(_hue), circle: true, onTap: _pickPicture),
              const SizedBox(width: 12),
              Expanded(
                child: box(
                  TextField(
                    controller: _name,
                    autofocus: _old == null,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                    style: ts(16, 700, c.text),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      counterText: '',
                      hintText: _rec ? 'e.g. House rent' : 'Service, e.g. Music streaming',
                      hintStyle: ts(15, 500, c.muted),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!_rec)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () async {
                  final pick = await _openPage<_Pick>(context, const ServicePicker());
                  if (pick?.service == null || !mounted) return;
                  setState(() {
                    _service = pick!.service!.id;
                    if (_name.text.trim().isEmpty) _name.text = pick.service!.name;
                  });
                },
                child: Text('Pick a popular service', style: ts(13, 700, c.link)),
              ),
            ),
          label('COLOUR'),
          HueRow(hue: _hue, custom: _custom, onPick: (h) => setState(() => _hue = h), onCustom: _pickColour),
        ],
        label('PRICE'),
        BigAmountField(label: 'Each payment', controller: _price, symbol: store.currency.symbol, autofocus: false, onChanged: () => setState(() {})),
        label('BILLING CYCLE'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final cy in BillingCycle.values) ChoiceChipPill(label: cy.label, selected: _cycle == cy, onTap: () => setState(() => _cycle = cy))],
        ),
        label('DATES'),
        box(
          Column(
            children: [
              line(
                'Start date',
                dateButton(date(_start), () async {
                  final d = await _pickDate(_start, 'Start date');
                  if (d != null) setState(() => _start = d);
                }),
              ),
              if (_rec)
                line(
                  'Number of payments',
                  SizedBox(
                    width: 84,
                    child: TextField(
                      controller: _count,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.end,
                      maxLength: 3,
                      onChanged: (_) => setState(() {}),
                      style: ts(15, 700, c.text),
                      decoration: InputDecoration(border: InputBorder.none, counterText: '', hintText: 'No end', hintStyle: ts(15, 500, c.muted)),
                    ),
                  ),
                  note: _lastPaymentNote(),
                )
              else
                line(
                  'End date',
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_end != null)
                        IconButton(
                          onPressed: () => setState(() => _end = null),
                          tooltip: 'No end date',
                          icon: AppIcon(ms('close'), size: 18, color: c.muted),
                        ),
                      dateButton(_end == null ? 'None' : date(_end!), () async {
                        final d = await _pickDate(_end ?? firstRenewal, 'End date');
                        if (d != null) setState(() => _end = d);
                      }),
                    ],
                  ),
                  note: 'When you cancel, it stops here.',
                ),
              if (!_rec)
                line(
                  'Free trial',
                  KaasiSwitch(
                    value: _trialEnd != null,
                    onChanged: (on) => setState(() => _trialEnd = on ? DateTime(_start.year, _start.month, _start.day + 30) : null),
                  ),
                ),
              if (_trialEnd != null)
                line(
                  'Trial ends',
                  dateButton(date(_trialEnd!), () async {
                    final d = await _pickDate(_trialEnd!, 'Trial ends');
                    if (d != null) setState(() => _trialEnd = d);
                  }),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (!_rec)
          Text(
            _trialEnd != null
                ? 'Free until ${date(_trialEnd!)}; the first payment is that day.'
                : 'First payment ${date(firstPay)}, then ${DateFormat('d MMM yyyy').format(firstRenewal)}.',
            style: ts(12, 600, c.muted),
          ),
        label('CATEGORY'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final m in cats) ChoiceChipPill(label: m.name, selected: main?.id == m.id, onTap: () => setState(() => _category = m.id))],
        ),
        if (main != null) ...[
          label('SUB-CATEGORY'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ChoiceChipPill(
                label: subs.isEmpty ? main.name : 'Just ${main.name}',
                selected: _category == main.id,
                onTap: () => setState(() => _category = main.id),
              ),
              for (final s in subs) ChoiceChipPill(label: s.name, selected: _category == s.id, onTap: () => setState(() => _category = s.id)),
              _OutlinePill(
                label: 'Sub-category',
                onTap: () async {
                  final made = await showNewCategorySheet(context, income: false, parent: main);
                  if (made != null && mounted) setState(() => _category = made.id);
                },
              ),
            ],
          ),
        ],
        label('PAID FROM'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            ChoiceChipPill(label: 'Not set', selected: _account == null, onTap: () => setState(() => _account = null)),
            for (final a in store.moneyAccounts) ChoiceChipPill(label: a.name, selected: _account == a.id, onTap: () => setState(() => _account = a.id)),
          ],
        ),
        label('NOTE'),
        box(
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 4,
            maxLength: 200,
            style: ts(14, 500, c.text),
            decoration: InputDecoration(
              border: InputBorder.none,
              counterText: '',
              hintText: 'e.g. Family plan, shared with Amal',
              hintStyle: ts(14, 500, c.muted),
            ),
          ),
        ),
        label('NOTIFICATIONS'),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              line(
                _rec ? 'Due-date reminder' : 'Renewal reminder',
                KaasiSwitch(value: _remind, onChanged: _setRemind),
                note: isBrowser ? 'Comes on your phone, at 9 AM.' : 'At 9 AM.',
              ),
              if (_remind)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final e in remindChoices.entries)
                        ChoiceChipPill(label: e.value, selected: _remindDays == e.key, onTap: () => setState(() => _remindDays = e.key)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        PillButton(
          label: _old == null ? (_rec ? 'Add bill' : 'Add subscription') : 'Save',
          onTap: !ok
              ? null
              : () {
                  store.saveSubscription(
                    Subscription(
                      id: _old?.id ?? store.newSubscriptionId(),
                      name: _name.text.trim(),
                      icon: iconKey(_icon),
                      hue: _hue,
                      price: price,
                      cycle: _cycle,
                      start: _start,
                      end: _rec ? _endFromCount() : _end,
                      trialEnd: _rec ? null : _trialEnd,
                      recurring: _rec,
                      categoryId: _category,
                      accountId: _account,
                      note: _note.text.trim(),
                      remind: _remind,
                      remindDays: _remindDays,
                      service: _service,
                      paid: _old?.paid ?? const {},
                      skipped: _old?.skipped ?? const {},
                    ),
                  );
                  Navigator.of(context).pop();
                },
        ),
        if (_old != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () async {
              final old = _old;
              final yes = await confirmAction(
                context,
                title: 'Delete ${old.name}?',
                message: 'To keep it in the list as ended, set an end date instead.',
                action: 'Delete',
              );
              if (!yes || !context.mounted) return;
              Navigator.of(context).pop();
              store.deleteSubscription(old.id);
              showToast(context, 'Deleted ${old.name}.', onUndo: () => store.saveSubscription(old));
            },
            child: Text(_rec ? 'Delete bill' : 'Delete subscription', style: ts(15, 700, c.warn)),
          ),
        ],
      ],
    );
  }
}
