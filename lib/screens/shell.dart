import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../data/bill_parser.dart';
import '../platform/platform.dart';
import '../services/notification_capture.dart';
import '../services/notification_log.dart';
import '../services/phone_system.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';
import 'accounts_screen.dart';
import 'goals_screen.dart';
import 'lend_borrow_screen.dart';
import 'add_entry_screen.dart';
import 'analytics_screen.dart';
import 'assets_screen.dart';
import 'desktop_shell.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'notifications_screen.dart';
import 'review_screen.dart';
import 'settings_screen.dart';
import 'subscriptions_screen.dart';
import 'capture_screens.dart';
import 'quick_split_screen.dart';

const navClearance = 120.0;

/// What opens above the bar.
enum _Pop { none, add, menu }

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  _Pop _pop = _Pop.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _takeNotices();
    NotificationLog.refresh(context.read<KaasiStore>());
    if (!isBrowser) {
      OcrModels.state.addListener(_scanChanged);
      OcrModels.check();
      final store = context.read<KaasiStore>();
      // Quick add from the widget wrote to the database; these balances are old.
      PhoneSystem.listen(_launch, onReload: () => store.flush().then((_) => store.loadData()));
      PhoneSystem.takeLaunch().then((a) {
        if (a != null && mounted) _launch(a);
      });
    }
  }

  /// A home-screen widget button or a reminder notification.
  void _launch(LaunchAction a) {
    final store = context.read<KaasiStore>();
    final nav = Navigator.of(context);
    nav.popUntil((r) => r.isFirst);
    setState(() => _pop = _Pop.none);
    switch (a) {
      case AddAction(:final kind):
        nav.push(MaterialPageRoute(builder: (_) => AddEntryScreen(kind: kind), fullscreenDialog: true));
      case CheckAction():
        setState(() => _tab = 0);
        store.showMorningCheck();
      case ReviewAction():
        setState(() => _tab = 3);
      case SubscriptionsAction():
        nav.push(MaterialPageRoute(builder: (_) => const SubscriptionsScreen()));
      case LoanAction(:final loanId):
        final loan = store.accounts.where((x) => x.id == loanId).firstOrNull;
        setState(() => _tab = 2);
        if (loan == null) return showToast(context, 'That loan is settled.');
        showRepaySheet(context, loan);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    OcrModels.state.removeListener(_scanChanged);
    super.dispose();
  }

  // Bring in payments caught while Kaasi was in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _takeNotices();
    NotificationLog.refresh(context.read<KaasiStore>());
    // The wallpaper may have changed.
    if (!isBrowser) PhoneSystem.palette().then((p) => mounted ? context.read<KaasiStore>().setPalette(p) : null);
  }

  Future<void> _takeNotices() async {
    if (isBrowser) return;
    final raw = await NotificationCapture.take();
    if (raw.isEmpty || !mounted) return;
    context.read<KaasiStore>().importNotices(raw);
  }

  /// [page]: slides in, instead of rising like an entry form.
  void _open(Widget screen, {bool page = false}) {
    setState(() => _pop = _Pop.none);
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen, fullscreenDialog: !page));
  }

  /// On once the text reader is downloaded in Settings; never on phones it can't run on.
  bool get _canScan => OcrModels.state.value == OcrState.ready;

  void _scanChanged() => setState(() {});

  Future<void> _scan() async {
    setState(() => _pop = _Pop.none);
    final source = await showKaasiSheet<ImageSource>(context, (ctx) {
      final c = ctx.c;
      Widget option(String icon, String title, String sub, ImageSource s) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: IconTile(icon: ms(icon), swatch: Swatch(c.link, c.accentTint), size: 44, circle: true),
        title: Text(title, style: ts(16, 700, c.text)),
        subtitle: Text(sub, style: ts(13, 500, c.muted)),
        onTap: () => Navigator.of(ctx).pop(s),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Scan a bill', style: ts(19, 800, c.text)),
          const SizedBox(height: 4),
          Text('Lay the bill flat in good light, with the total in view.', style: ts(13, 500, c.muted, height: 1.4)),
          const SizedBox(height: 10),
          option('photo_camera', 'Take a photo', 'Opens your camera', ImageSource.camera),
          option('photo_library', 'Choose a photo', 'A bill you already photographed', ImageSource.gallery),
        ],
      );
    });
    if (source == null || !mounted) return;
    var reading = false;
    ScannedBill? bill;
    try {
      bill = await scanBill(
        source: source,
        onReading: () {
          reading = true;
          showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const _ReadingCard());
        },
      );
    } catch (_) {
      if (reading && mounted) Navigator.of(context).pop();
      if (mounted) showToast(context, "Kaasi couldn't read that photo. Try again, or add the bill by hand.");
      return;
    }
    if (!mounted) return;
    if (reading) Navigator.of(context).pop();
    if (bill == null) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddEntryScreen(bill: bill), fullscreenDialog: true));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (isDesktop(context)) return const DesktopShell();
    final reviewCount = context.watch<KaasiStore>().detections.length;
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(index: _tab, children: const [HomeScreen(), AnalyticsScreen(), AccountsScreen(), ReviewScreen()]),
          if (_pop != _Pop.none) ...[
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _pop = _Pop.none),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: ColoredBox(color: c.scrim),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 112,
              child: _pop == _Pop.add
                  ? _AddMenu(onPick: _open, onScan: _canScan ? _scan : null)
                  : _MoreMenu(
                      accountsOpen: _tab == 2,
                      onAccounts: () => setState(() {
                        _tab = 2;
                        _pop = _Pop.none;
                      }),
                      onAssets: () => _open(const AssetsScreen(), page: true),
                      onCapture: () => _open(const SmartCaptureScreen(), page: true),
                      onSplit: () {
                        setState(() => _pop = _Pop.none);
                        openQuickSplit(context);
                      },
                      onSubscriptions: () => _open(const SubscriptionsScreen(), page: true),
                      onRecurring: () => _open(const RecurringScreen(), page: true),
                      onGoals: () => _open(const GoalsScreen(), page: true),
                      onLend: () => _open(const LendBorrowScreen(), page: true),
                      onSettings: () => _open(const SettingsScreen(), page: true),
                    ),
            ),
          ],
          Positioned(
            left: 16,
            right: 16,
            bottom: 18,
            child: SafeArea(
              top: false,
              child: _NavBar(
                tab: _tab,
                pop: _pop,
                reviewCount: reviewCount,
                onTab: (i) => setState(() {
                  _tab = i;
                  _pop = _Pop.none;
                }),
                onAdd: () => setState(() => _pop = _pop == _Pop.add ? _Pop.none : _Pop.add),
                onMenu: () => setState(() => _pop = _pop == _Pop.menu ? _Pop.none : _Pop.menu),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.tab, required this.pop, required this.reviewCount, required this.onTab, required this.onAdd, required this.onMenu});
  final int tab;
  final _Pop pop;
  final int reviewCount;
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final menuOpen = pop == _Pop.add;
    // Accounts lives in the menu, so the menu tab lights up for it.
    Widget item(int i, String icon, String label, {int badge = 0, bool? selected, VoidCallback? onTap}) {
      final on = selected ?? tab == i;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: label,
          child: InkResponse(
            onTap: onTap ?? () => onTab(i),
            containedInkWell: true,
            highlightShape: BoxShape.rectangle,
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 56,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AppIcon(icon, size: 22, color: on ? c.link : c.inactive),
                      const SizedBox(height: 3),
                      Text(label, style: ts(11, on ? 700 : 600, on ? c.text : c.inactive)),
                    ],
                  ),
                  if (badge > 0)
                    Positioned(
                      top: 4,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Transform.translate(
                          offset: const Offset(14, 0),
                          child: Container(
                            constraints: const BoxConstraints(minWidth: 18),
                            height: 18,
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: BoxDecoration(color: const Color(0xFFFF6B4A), borderRadius: BorderRadius.circular(9)),
                            // No Container alignment: it would stretch the badge to the tab width.
                            child: Text(
                              '$badge',
                              textAlign: TextAlign.center,
                              style: ts(11, 800, const Color(0xFF1A0A05), height: 18 / 11),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.none,
      child: Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: c.nav,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: c.border),
          boxShadow: [BoxShadow(color: c.isDark ? const Color(0x8C000000) : const Color(0x29101228), blurRadius: 36, offset: const Offset(0, 16))],
        ),
        // Its own ink layer, so ripples draw on the bar.
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            children: [
              item(0, ms('home'), 'Home'),
              item(1, ms('bar_chart'), 'Analytics'),
              Expanded(
                child: Transform.translate(
                  offset: const Offset(0, -13),
                  child: Center(
                    child: Semantics(
                      button: true,
                      label: menuOpen ? 'Close add menu' : 'Add',
                      child: GestureDetector(
                        onTap: onAdd,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 68,
                          height: 68,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: c.bg, shape: BoxShape.circle),
                          child: Container(
                            width: 58,
                            height: 58,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: c.accent,
                              shape: BoxShape.circle,
                              boxShadow: const [BoxShadow(color: Color(0x33101228), blurRadius: 16, offset: Offset(0, 6))],
                            ),
                            child: AnimatedRotation(
                              turns: menuOpen ? 0.125 : 0,
                              duration: const Duration(milliseconds: 200),
                              child: AppIcon(ms('add'), size: 26, color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              item(3, ms('inbox'), 'Review', badge: reviewCount),
              item(-1, ms(pop == _Pop.menu ? 'close' : 'menu'), 'Menu', selected: pop == _Pop.menu || (tab == 2 && pop == _Pop.none), onTap: onMenu),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddMenu extends StatelessWidget {
  const _AddMenu({required this.onPick, this.onScan});
  final ValueChanged<Widget> onPick;
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _MenuCard(
      children: [
        _MenuRow(ms('north_east'), c.swatch(Hue.orange), 'Add expense', 'Money you spent', () => onPick(const AddEntryScreen(kind: EntryKind.expense))),
        _MenuRow(ms('south_west'), c.swatch(Hue.green), 'Add income', 'Money you received', () => onPick(const AddEntryScreen(kind: EntryKind.income))),
        _MenuRow(
          ms('swap_horiz'),
          c.swatch(Hue.purple),
          'Transfer',
          'Move money between your accounts',
          () => onPick(const AddEntryScreen(kind: EntryKind.transfer)),
        ),
        if (onScan != null) _MenuRow(ms('photo_camera'), Swatch(c.link, c.accentTint), 'Scan a bill', 'Take a photo, we fill in the details', onScan!),
      ],
    );
  }
}

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({
    required this.accountsOpen,
    required this.onAccounts,
    required this.onAssets,
    required this.onCapture,
    required this.onSplit,
    required this.onSubscriptions,
    required this.onRecurring,
    required this.onGoals,
    required this.onLend,
    required this.onSettings,
  });
  final bool accountsOpen;
  final VoidCallback onAccounts;
  final VoidCallback onAssets;
  final VoidCallback onCapture;
  final VoidCallback onSplit;
  final VoidCallback onSubscriptions;
  final VoidCallback onRecurring;
  final VoidCallback onGoals;
  final VoidCallback onLend;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return _MenuCard(
      pinned: [_MenuRow(ms('settings'), c.swatch(Hue.gray), 'Settings', 'Preferences and backup', onSettings)],
      // The first few show; the rest scroll. Settings stays in reach below.
      children: [
        _MenuRow(ms('account_balance_wallet'), c.swatch(Hue.blue), 'Accounts', 'Cash, banks and cards', onAccounts, selected: accountsOpen),
        _MenuRow(ms('flag'), c.swatch(Hue.green), 'Goals', 'Save up for something', onGoals),
        _MenuRow(ms('autorenew'), c.swatch(Hue.pink), 'Subscriptions', 'Netflix, Spotify, iCloud', onSubscriptions),
        _MenuRow(ms('receipt_long'), c.swatch(Hue.blue), 'Bills', 'Rent, insurance, electricity', onRecurring),
        _MenuRow(ms('handshake'), c.swatch(Hue.green), 'Lend & borrow', 'Who owes whom', onLend),
        _MenuRow(ms('real_estate_agent'), c.swatch(Hue.orange), 'Assets', 'What you own', onAssets),
        _MenuRow(ms('call_split'), c.swatch(Hue.orange), 'Quick split', 'Share a bill', onSplit),
        _MenuRow(ms('sms'), c.swatch(Hue.blue), 'Smart capture', 'Read bank messages', onCapture),
      ],
    );
  }
}

class _MenuCard extends StatefulWidget {
  const _MenuCard({required this.children, this.pinned = const []});
  final List<Widget> children;

  /// Always visible under the scrolling rows.
  final List<Widget> pinned;

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  final _scroll = ScrollController();

  /// About five rows; the next one peeks out so it is clear there is more.
  static const _visible = 5.5 * 66.0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: c.border),
        boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 60, offset: Offset(0, 24))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: _visible),
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                child: Column(mainAxisSize: MainAxisSize.min, children: widget.children),
              ),
            ),
          ),
          if (widget.pinned.isNotEmpty) ...[Divider(height: 9, indent: 12, endIndent: 12, color: c.border), ...widget.pinned],
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.swatch, this.title, this.sub, this.onTap, {this.selected = false});
  final String icon;
  final Swatch swatch;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? c.accentTint : Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                IconTile(icon: icon, swatch: swatch, size: 44, circle: true),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: ts(16, 700, c.text)),
                      const SizedBox(height: 2),
                      Text(sub, style: ts(13, 500, c.muted)),
                    ],
                  ),
                ),
                AppIcon(ms('chevron_right'), size: 16, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ScreenHeader extends StatelessWidget {
  const ScreenHeader({super.key, required this.title, this.overline});
  final String title;
  final String? overline;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (overline != null) Text(overline!, style: ts(13, 500, c.muted)),
                Text(title, style: ts(26, 800, c.text, spacing: -0.6)),
              ],
            ),
          ),
          RoundIconButton(
            icon: ms('search'),
            label: 'Search entries',
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen(focusSearch: true))),
          ),
          const SizedBox(width: 8),
          const NotificationBell(),
        ],
      ),
    );
  }
}

class _ReadingCard extends StatelessWidget {
  const _ReadingCard();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Center(
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: c.link)),
              const SizedBox(height: 14),
              Text('Reading your bill…', style: ts(15, 700, c.text)),
              const SizedBox(height: 2),
              Text('On your phone, nothing is uploaded', style: ts(12, 500, c.muted)),
            ],
          ),
        ),
      ),
    );
  }
}
