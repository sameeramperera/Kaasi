import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/kaasi_store.dart';
import 'platform/platform.dart';
import 'screens/onboarding_screen.dart';
import 'screens/shell.dart';
import 'theme/kaasi_theme.dart';
import 'widgets/layout.dart';

class KaasiApp extends StatelessWidget {
  const KaasiApp({super.key, this.online});

  /// Browser only: false while the phone is unreachable.
  final ValueListenable<bool>? online;

  @override
  Widget build(BuildContext context) {
    final mode = context.select<KaasiStore, ThemeMode>((s) => s.themeMode);
    final palette = context.select<KaasiStore, WallpaperPalette?>((s) => s.wallpaperColors ? s.palette : null);
    KaasiColors look(KaasiColors base) => palette?.apply(base) ?? base;
    return MaterialApp(
      title: 'Kaasi',
      debugShowCheckedModeBanner: false,
      themeMode: mode,
      theme: buildTheme(look(KaasiColors.light)),
      darkTheme: buildTheme(look(KaasiColors.dark)),
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        var page = kIsWeb ? child! : lockGate(child!);
        if (kIsWeb) {
          page = SelectableRoot(
            child: PhoneFrame(online: online, child: page),
          );
        }
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: const Color(0x00000000)),
          child: page,
        );
      },
      home: Selector<KaasiStore, bool>(selector: (_, s) => s.needsSetup, builder: (_, setup, _) => setup ? const OnboardingScreen() : const Shell()),
    );
  }
}

/// Browser layout: phone layout when narrow, desktop when wide.
class PhoneFrame extends StatelessWidget {
  const PhoneFrame({super.key, required this.child, this.online});
  final Widget child;
  final ValueListenable<bool>? online;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final app = isDesktop(context)
        ? child
        : ColoredBox(
            color: c.bg,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ClipRect(child: child),
              ),
            ),
          );
    final o = online;
    if (o == null) return app;
    return ValueListenableBuilder<bool>(
      valueListenable: o,
      builder: (context, up, _) => Column(
        children: [
          if (!up)
            Material(
              color: c.warn,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Text(
                    "Can't reach your phone. Keep Kaasi open on Settings → Use in browser, on the same Wi-Fi. Changes made now may not be saved.",
                    textAlign: TextAlign.center,
                    style: ts(13, 600, Colors.white),
                  ),
                ),
              ),
            ),
          Expanded(child: app),
        ],
      ),
    );
  }
}

/// Makes text selectable in the browser; the selection needs its own overlay.
class SelectableRoot extends StatefulWidget {
  const SelectableRoot({super.key, required this.child});
  final Widget child;

  @override
  State<SelectableRoot> createState() => _SelectableRootState();
}

class _SelectableRootState extends State<SelectableRoot> {
  final _entry = OverlayEntry(builder: (context) => SelectionArea(child: _Page.of(context)));

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Page(
    page: widget.child,
    child: Overlay(initialEntries: [_entry]),
  );
}

class _Page extends InheritedWidget {
  const _Page({required this.page, required super.child});
  final Widget page;

  static Widget of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_Page>()!.page;

  @override
  bool updateShouldNotify(_Page old) => old.page != page;
}
