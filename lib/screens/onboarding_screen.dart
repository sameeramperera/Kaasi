import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../platform/platform.dart';
import '../services/notification_capture.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/currency_picker.dart';
import 'accounts_screen.dart' show showAddAccountSheet;

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Draft {
  _Draft(this.group, this.icon, this.hue, String name, this.about, {this.on = false}) : name = TextEditingController(text: name);
  final AccountGroup group;
  final String icon;
  final Hue hue;
  final String about;
  final TextEditingController name;
  final amount = TextEditingController();
  bool on;
}

class _OnboardingScreenState extends State<OnboardingScreen> with WidgetsBindingObserver {
  /// Reading notifications needs Android.
  static final _askCapture = !isBrowser && defaultTargetPlatform == TargetPlatform.android;
  static final _steps = _askCapture ? 5 : 4;
  static final _done = _steps - 1;
  int _step = 0;
  bool _captureOn = false;
  int _pages = 1;
  bool _tried = false;
  final _pager = PageController();

  final _drafts = [
    _Draft(AccountGroup.cash, 'payments', Hue.gray, 'Cash', 'Notes and coins on you', on: true),
    _Draft(AccountGroup.bank, 'account_balance', Hue.blue, 'Bank', 'Salary or current account', on: true),
    _Draft(AccountGroup.bank, 'savings', Hue.teal, 'Savings', 'Savings or fixed deposit'),
    _Draft(AccountGroup.cash, 'contactless', Hue.orange, 'Mobile wallet', 'Phone wallet or prepaid card'),
    _Draft(AccountGroup.credit, 'credit_card', Hue.purple, 'Credit card', 'Enter what you owe on it now'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  // Back from Android's notification access screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _askCapture) _checkCapture();
  }

  Future<void> _checkCapture() async {
    final on = await NotificationCapture.isEnabled();
    if (mounted && on != _captureOn) setState(() => _captureOn = on);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pager.dispose();
    for (final d in _drafts) {
      d.name.dispose();
      d.amount.dispose();
    }
    super.dispose();
  }

  /// Going back keeps the later pages until the slide ends.
  void _go(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = step;
      if (step >= _pages) _pages = step + 1;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_pager.hasClients) _pager.animateToPage(step, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
    });
  }

  String? _nameProblem(KaasiStore store, _Draft d) {
    final n = d.name.text.trim();
    final clash = _drafts.any((o) => o != d && o.on && _drafts.indexOf(o) < _drafts.indexOf(d) && o.name.text.trim().toLowerCase() == n.toLowerCase());
    if (n.isNotEmpty && clash) return 'Two accounts can\'t share a name.';
    return store.accountNameProblem(n);
  }

  void _createAccounts() {
    final store = context.read<KaasiStore>();
    final on = _drafts.where((d) => d.on).toList();
    if (on.any((d) => _nameProblem(store, d) != null)) return setState(() => _tried = true);
    for (final d in on) {
      store.addAccount(name: d.name.text, group: d.group, iconName: d.icon, hue: d.hue, balance: parseAmount(d.amount.text) ?? 0);
      d.on = false; // Created: going back won't add it twice.
    }
    if (_askCapture) _checkCapture();
    _go(3);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final canContinue = _step != 2 || _drafts.any((d) => d.on) || store.accounts.isNotEmpty;
    final (label, VoidCallback onTap) = switch (_step) {
      0 => ('Get started', () => _go(1)),
      1 => ('Continue', () => _go(2)),
      2 => ('Continue', _createAccounts),
      3 when _askCapture && !_captureOn => ('Turn on smart capture', NotificationCapture.openSettings),
      3 when _askCapture => ('Continue', () => _go(4)),
      _ => ('Start using Kaasi', store.finishSetup),
    };
    final skipCapture = _askCapture && _step == 3 && !_captureOn;

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && (_step == 1 || _step == 2)) _go(_step - 1);
      },
      child: Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        children: [
                          if (_step == 1 || _step == 2) RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => _go(_step - 1)) else const SizedBox(width: 44),
                          Expanded(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                for (var i = 0; i < _steps; i++)
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(horizontal: 3),
                                    width: i == _step ? 18 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(color: i <= _step ? c.link : c.track, borderRadius: BorderRadius.circular(3)),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 44),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    // Swipe right to go back. The last step stays: its accounts are made.
                    child: NotificationListener<ScrollEndNotification>(
                      onNotification: (_) {
                        if (_pages != _step + 1) setState(() => _pages = _step + 1);
                        return false;
                      },
                      child: PageView.builder(
                        controller: _pager,
                        itemCount: _pages,
                        physics: _step >= 3 ? const NeverScrollableScrollPhysics() : const PageScrollPhysics(),
                        onPageChanged: (i) {
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _step = i);
                        },
                        itemBuilder: (_, i) => switch (i) {
                          0 => const _Welcome(),
                          1 => const _CurrencyStep(),
                          2 => _AccountsStep(drafts: _drafts, tried: _tried, nameProblem: (d) => _nameProblem(store, d), onChanged: () => setState(() {})),
                          3 when _askCapture => _CaptureStep(on: _captureOn),
                          _ => const _DoneStep(),
                        },
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: SizedBox(
                      width: double.infinity,
                      child: PillButton(label: label, height: 58, onTap: canContinue ? onTap : null),
                    ),
                  ),
                  if (skipCapture)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextButton(
                        onPressed: () => _go(_done),
                        child: Text('Not now', style: ts(15, 700, c.muted)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.sub);
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: ts(28, 800, c.text, spacing: -0.6)),
        const SizedBox(height: 6),
        Text(sub, style: ts(15, 500, c.muted, height: 1.4)),
        const SizedBox(height: 22),
      ],
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget point(String icon, Hue hue, String title, String sub) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: ms(icon), swatch: c.swatch(hue), size: 44, iconSize: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, 700, c.text)),
                const SizedBox(height: 2),
                Text(sub, style: ts(13, 500, c.muted, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
      children: [
        const Center(child: KaasiLogo(size: 104)),
        const SizedBox(height: 24),
        Text('Welcome to Kaasi', textAlign: TextAlign.center, style: ts(30, 800, c.text, spacing: -0.8)),
        const SizedBox(height: 6),
        Text('Make every cent count.', textAlign: TextAlign.center, style: ts(16, 500, c.muted)),
        const SizedBox(height: 40),
        point('account_balance_wallet', Hue.blue, 'All your finances in one place', 'Keep your cash, bank accounts, savings, and financial records organized.'),
        point('receipt_long', Hue.orange, 'Every expense, accounted for', 'Keep track of your daily spending and know where your money goes.'),
        point('bar_chart', Hue.teal, 'Understand your finances', 'Turn your income and expenses into meaningful insights.'),
        const SizedBox(height: 8),
        Text("You're just a minute away from getting started.", textAlign: TextAlign.center, style: ts(13, 500, c.muted)),
      ],
    );
  }
}

class _CurrencyStep extends StatefulWidget {
  const _CurrencyStep();

  @override
  State<_CurrencyStep> createState() => _CurrencyStepState();
}

class _CurrencyStepState extends State<_CurrencyStep> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final list = findCurrencies(_query);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      itemCount: list.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Heading('Your currency', 'Every amount shows in this. You can change it later in Settings.'),
              CurrencySearch(onChanged: (v) => setState(() => _query = v)),
              const SizedBox(height: 14),
              if (list.isEmpty) Center(child: Text('No currency matches', style: ts(14, 500, c.muted))),
            ],
          );
        }
        final x = list[i - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _SelectCard(
            selected: store.currencyCode == x.code,
            onTap: () => store.setCurrency(x.code),
            label: x.name,
            child: Row(
              children: [
                CurrencyBadge(x),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(x.name, style: ts(15, 700, c.text)),
                      Text('${x.code} · ${x.symbol}', style: ts(13, 500, c.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AccountsStep extends StatelessWidget {
  const _AccountsStep({required this.drafts, required this.tried, required this.nameProblem, required this.onChanged});
  final List<_Draft> drafts;
  final bool tried;
  final String? Function(_Draft) nameProblem;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      children: [
        const _Heading('Your accounts', 'Pick the ones you use and enter what\'s in each today. Kaasi counts from there.'),
        for (final a in store.accounts) ...[
          _SelectCard(
            selected: true,
            label: a.name,
            onTap: () => showAddAccountSheet(context, editing: a),
            child: Row(
              children: [
                IconTile(icon: a.icon, swatch: c.swatch(a.hue)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(a.name, style: ts(15, 700, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                Text(store.money(a.balance), style: ts(15, 800, a.balance < 0 ? c.warn : c.text)),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        for (final d in drafts) ...[
          _DraftCard(draft: d, symbol: store.currency.symbol, problem: tried && d.on ? nameProblem(d) : null, onChanged: onChanged),
          const SizedBox(height: 10),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => showAddAccountSheet(context),
            icon: AppIcon(ms('add'), size: 16, color: c.link),
            label: Text('Add another account', style: ts(14, 700, c.link)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Text('Money lent or borrowed can be added later, from Accounts.', style: ts(13, 500, c.muted, height: 1.4)),
        ),
      ],
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.draft, required this.symbol, required this.problem, required this.onChanged});
  final _Draft draft;
  final String symbol;
  final String? problem;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final d = draft;
    final credit = d.group == AccountGroup.credit;
    Widget field({required TextEditingController ctrl, required String hint, Widget? prefix}) => Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          ?prefix,
          Expanded(
            child: TextField(
              controller: ctrl,
              maxLength: 16,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), AmountInputFormatter()],
              onChanged: (_) => onChanged(),
              style: ts(15, 600, c.text),
              decoration: InputDecoration(border: InputBorder.none, isDense: true, counterText: '', hintText: hint, hintStyle: ts(15, 500, c.muted)),
            ),
          ),
        ],
      ),
    );

    return _SelectCard(
      selected: d.on,
      label: d.name.text,
      onTap: () {
        d.on = !d.on;
        onChanged();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: ms(d.icon), swatch: c.swatch(d.hue)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (d.on)
                      Container(
                        height: 40,
                        padding: const EdgeInsets.only(left: 10, right: 6),
                        decoration: BoxDecoration(
                          color: c.surface2,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: problem != null ? c.warn : c.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: d.name,
                                maxLength: 24,
                                textCapitalization: TextCapitalization.words,
                                onChanged: (_) => onChanged(),
                                style: ts(15, 700, c.text),
                                decoration: InputDecoration(border: InputBorder.none, isDense: true, counterText: '', hintText: 'Account name', hintStyle: ts(15, 500, c.muted)),
                              ),
                            ),
                            AppIcon(ms('edit'), size: 16, color: c.muted),
                          ],
                        ),
                      )
                    else
                      Text(d.name.text.trim().isEmpty ? 'Account name' : d.name.text.trim(), style: ts(15, 700, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text(d.on ? 'Tap the name to change it' : d.about, style: ts(13, 500, c.muted)),
                  ],
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !d.on
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(credit ? 'Owed now' : 'Balance today', style: ts(12, 700, c.muted)),
                        const SizedBox(height: 6),
                        field(
                          ctrl: d.amount,
                          hint: 'Amount',
                          prefix: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Text(symbol, style: ts(15, 700, c.muted)),
                          ),
                        ),
                        if (problem != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6, left: 4),
                            child: Text(problem!, style: ts(12, 600, c.warn)),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SelectCard extends StatelessWidget {
  const _SelectCard({required this.selected, required this.onTap, required this.label, required this.child});
  final bool selected;
  final VoidCallback onTap;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: selected,
      label: label,
      child: Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: selected ? c.link : c.border, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: child),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: selected ? c.accent : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? c.accent : c.muted.withValues(alpha: 0.5), width: 1.5),
                    ),
                    child: selected ? Center(child: AppIcon(ms('check'), size: 16, color: Colors.white)) : null,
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

class _CaptureStep extends StatelessWidget {
  const _CaptureStep({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget point(String icon, Hue hue, String title, String sub) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: ms(icon), swatch: c.swatch(hue), size: 40, iconSize: 20),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, 700, c.text)),
                const SizedBox(height: 2),
                Text(sub, style: ts(13, 500, c.muted, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      children: [
        const _Heading('Smart capture', 'Let Kaasi spot payments for you, so you type less.'),
        if (on) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: c.posTint, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                AppIcon(ms('check'), size: 20, color: c.pos),
                const SizedBox(width: 10),
                Expanded(child: Text('Smart capture is on.', style: ts(14, 700, c.pos))),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],
        point('inbox', Hue.blue, 'Reads payment notifications', 'When your bank, card or wallet app tells you about a payment, Kaasi picks out the amount and the shop.'),
        point('preview', Hue.orange, 'You check before it counts', 'Found payments wait in Review. Nothing is added until you tap Add.'),
        point('lock', Hue.teal, 'Stays on this phone', 'Messages are read on this phone, with no internet. Kaasi keeps only the ones that look like payments.'),
        point('settings', Hue.gray, 'Your choice', "Android will ask you to allow notification access for Kaasi. You can turn it on or off later in Settings."),
      ],
    );
  }
}

class _DoneStep extends StatelessWidget {
  const _DoneStep();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final total = store.accounts.fold<double>(0, (t, a) => t + a.balance);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
      children: [
        Center(
          child: IconTile(icon: ms('check'), swatch: Swatch(c.pos, c.posTint), size: 72, iconSize: 36, circle: true),
        ),
        const SizedBox(height: 20),
        Text('You\'re all set', textAlign: TextAlign.center, style: ts(28, 800, c.text, spacing: -0.6)),
        const SizedBox(height: 6),
        Text('Kaasi starts from these balances.', textAlign: TextAlign.center, style: ts(15, 500, c.muted)),
        const SizedBox(height: 24),
        KaasiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Net worth', style: ts(13, 600, c.muted)),
              const SizedBox(height: 2),
              Text(store.money(total), style: ts(30, 800, total < 0 ? c.warn : c.text, spacing: -0.8)),
              const SizedBox(height: 12),
              for (final a in store.accounts)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      IconTile(icon: a.icon, swatch: c.swatch(a.hue), size: 34, iconSize: 18, radius: 11),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(a.name, style: ts(15, 600, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                      Text(store.money(a.balance), style: ts(15, 700, a.balance < 0 ? c.warn : c.text)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
