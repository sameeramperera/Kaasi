import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../services/phone_system.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';
import 'add_entry_screen.dart';

/// The widget's add sheet over the home screen; the engine stays running between taps.
class QuickAddApp extends StatefulWidget {
  const QuickAddApp({super.key});

  @override
  State<QuickAddApp> createState() => _QuickAddAppState();
}

class _QuickAddAppState extends State<QuickAddApp> {
  final _nav = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  /// Counts taps, so an older sheet closing doesn't close a newer one.
  int _tap = 0;

  @override
  void initState() {
    super.initState();
    PhoneSystem.listenQuick(_open);
    // The tap that started the engine.
    PhoneSystem.takeLaunch().then((a) {
      if (a is AddAction) _open(a.kind);
    });
  }

  Future<void> _open(EntryKind kind) async {
    final tap = ++_tap;
    final store = context.read<KaasiStore>();
    _messenger.currentState?.hideCurrentSnackBar();
    _nav.currentState?.popUntil((r) => r.isFirst);
    // Kaasi may have changed things since the last tap.
    await store.flush();
    await store.loadSettings();
    await store.loadData();
    store.setPalette(await PhoneSystem.palette());
    final ctx = _nav.currentContext;
    if (ctx == null || !ctx.mounted || tap != _tap) return;
    if (store.needsSetup) {
      showToast(ctx, 'Open Kaasi and finish setting it up first.');
      await lastToast?.closed;
      return _close(tap);
    }
    final before = lastToast;
    await showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      useSafeArea: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      barrierColor: ctx.c.scrim,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.92,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: AddEntryScreen(key: ValueKey(tap), kind: kind),
        ),
      ),
    );
    if (tap != _tap) return;
    // Saved: leave the toast up so Undo can still be tapped.
    final toast = lastToast;
    if (toast != null && toast != before) await toast.closed;
    await _close(tap);
  }

  Future<void> _close(int tap) async {
    if (tap != _tap) return;
    _tap++; // Closed: later calls for this tap do nothing.
    _messenger.currentState?.hideCurrentSnackBar();
    _nav.currentState?.popUntil((r) => r.isFirst);
    await context.read<KaasiStore>().flush();
    await PhoneSystem.dataChanged();
    await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final palette = store.wallpaperColors ? store.palette : null;
    KaasiColors look(KaasiColors base) => palette?.apply(base) ?? base;
    return MaterialApp(
      title: 'Kaasi',
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      navigatorKey: _nav,
      scaffoldMessengerKey: _messenger,
      themeMode: store.themeMode,
      theme: buildTheme(look(KaasiColors.light)),
      darkTheme: buildTheme(look(KaasiColors.dark)),
      home: Scaffold(
        backgroundColor: Colors.transparent,
        // Tapping the home screen around the toast closes it.
        body: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => _close(_tap)),
      ),
    );
  }
}
