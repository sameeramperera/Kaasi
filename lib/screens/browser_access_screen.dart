import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/kaasi_store.dart';
import '../services/lan_server.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';

Future<void> openBrowserAccess(BuildContext context) async {
  final p = await SharedPreferences.getInstance();
  if (!context.mounted) return;
  if (p.getBool('lanConsent') != true) {
    final ok = await showDialog<bool>(context: context, builder: (_) => const _ConsentDialog());
    if (ok != true || !context.mounted) return;
    await p.setBool('lanConsent', true);
    if (!context.mounted) return;
  }
  final access = BrowserAccess.instance;
  if (!access.on && !access.starting) access.start(context.read<KaasiStore>());
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BrowserAccessScreen()));
}

class _ConsentDialog extends StatelessWidget {
  const _ConsentDialog();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget point(String icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppIcon(ms(icon), size: 18, color: c.link),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: ts(13, 500, c.text, height: 1.4))),
        ],
      ),
    );
    return AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      title: Text('Use Kaasi in a browser?', style: ts(19, 800, c.text)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Your phone will let a computer on the same Wi-Fi open Kaasi and change your entries.', style: ts(13, 500, c.muted, height: 1.4)),
          point('wifi', 'Only devices on this Wi-Fi can connect, and only with the PIN shown on your phone. Nothing goes to the internet.'),
          point('visibility', 'It runs until you turn it off here, while Kaasi is open on your phone. After 30 minutes with no browser using it, it turns off by itself.'),
          point('info', 'To do this, Kaasi uses Android\'s network permission. Kaasi uses it for nothing else.'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text('Cancel', style: ts(14, 700, c.muted)),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text('Turn on', style: ts(14, 700, c.link)),
        ),
      ],
    );
  }
}

/// App-wide, so the server keeps running across screens.
class BrowserAccess extends ChangeNotifier {
  BrowserAccess._();
  static final instance = BrowserAccess._();
  static const _screen = MethodChannel('kaasi/screen');

  LanServer? server;
  bool starting = false;

  String? problem;

  bool idleStopped = false;

  bool get on => server != null;

  Future<void> start(KaasiStore store) async {
    if (on || starting) return;
    starting = true;
    problem = null;
    idleStopped = false;
    notifyListeners();
    try {
      final s = LanServer(store: store, files: await LanServer.loadWebFiles())..onIdleStop = _idle;
      await s.start();
      s.browsers.addListener(_browsersChanged);
      server = s;
    } on NoWifi {
      problem = 'Connect your phone to Wi-Fi first, then try again. Your computer needs to be on the same Wi-Fi.';
    } on NoWebFiles {
      problem = 'This copy of Kaasi was built without the browser version. Build it with tool/build_apk.sh.';
    } catch (e) {
      problem = "Couldn't start: $e";
    }
    starting = false;
    notifyListeners();
  }

  Future<void> stop() async {
    final s = server;
    server = null;
    _keepScreenOn(false);
    notifyListeners();
    s?.browsers.removeListener(_browsersChanged);
    await s?.stop();
  }

  void _idle() {
    idleStopped = true;
    stop();
  }

  // The screen stays on while a browser is connected, so Android doesn't suspend Kaasi.
  void _browsersChanged() {
    _keepScreenOn(server?.browsers.value.isNotEmpty ?? false);
    notifyListeners();
  }

  void _keepScreenOn(bool on) => _screen.invokeMethod('keepOn', on).catchError((_) => null);
}

class BrowserAccessTile extends StatelessWidget {
  const BrowserAccessTile({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: BrowserAccess.instance,
      builder: (context, _) {
        final a = BrowserAccess.instance;
        final on = a.on;
        return KaasiCard(
          padding: EdgeInsets.zero,
          radius: 24,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: () => openBrowserAccess(context),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Row(
                  children: [
                    IconTile(icon: ms('computer'), swatch: c.swatch(on ? Hue.green : Hue.blue), size: 40, iconSize: 20, circle: true),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Use in browser', style: ts(15, 700, c.text)),
                          const SizedBox(height: 2),
                          Text(on ? a.server!.address!.authority : 'Open Kaasi on a computer', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(on ? 'On' : 'Off', style: ts(13, 700, on ? c.pos : c.muted)),
                    const SizedBox(width: 8),
                    AppIcon(ms('chevron_right'), size: 18, color: c.muted),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class BrowserAccessScreen extends StatelessWidget {
  const BrowserAccessScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: BrowserAccess.instance,
          builder: (context, _) {
            final a = BrowserAccess.instance;
            final server = a.server;
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Row(
                  children: [
                    RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                    const SizedBox(width: 12),
                    Text('Use in browser', style: ts(26, 800, c.text, spacing: -0.6)),
                  ],
                ),
                const SizedBox(height: 22),
                if (server == null) ...[
                  _StatusCard(
                    on: false,
                    busy: a.starting,
                    title: a.starting ? 'Turning on…' : 'Off',
                    text: a.starting
                        ? 'Getting the address ready.'
                        : a.problem ??
                              (a.idleStopped
                                  ? 'Turned off after 30 minutes with no browser using it.'
                                  : 'Open Kaasi on a computer on the same Wi-Fi, with your entries from this phone.'),
                    warn: a.problem != null,
                  ),
                  const SizedBox(height: 16),
                  if (!a.starting) PillButton(label: 'Turn on', icon: ms('wifi'), onTap: () => a.start(context.read<KaasiStore>())),
                  const SizedBox(height: 18),
                  const _Points(),
                ] else ...[
                  ValueListenableBuilder<List<String>>(
                    valueListenable: server.browsers,
                    builder: (_, list, _) => _StatusCard(
                      on: true,
                      title: list.isEmpty ? 'Waiting for a browser' : 'Connected',
                      text: list.isEmpty ? 'Follow the steps below.' : list.join(', '),
                      action: list.isEmpty ? null : ('Sign out', server.signOutAll),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const SectionLabel('On your computer'),
                  const SizedBox(height: 10),
                  KaasiCard(
                    padding: const EdgeInsets.all(16),
                    radius: 24,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Step(
                          number: 1,
                          title: 'Open this address',
                          child: _CopyAddress(address: server.address.toString()),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Container(height: 1, color: c.border),
                        ),
                        _Step(
                          number: 2,
                          title: 'Enter this PIN',
                          child: ValueListenableBuilder<String>(
                            valueListenable: server.pin,
                            builder: (_, pin, _) => _PinBoxes(pin: pin),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  const _Points(),
                  const SizedBox(height: 22),
                  _TurnOffButton(onTap: a.stop),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.on, required this.title, required this.text, this.busy = false, this.warn = false, this.action});
  final bool on;
  final bool busy;
  final bool warn;
  final String title;
  final String text;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final sw = c.swatch(on ? Hue.green : (warn ? Hue.orange : Hue.blue));
    return KaasiCard(
      padding: const EdgeInsets.all(20),
      radius: 24,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: sw.bg, borderRadius: BorderRadius.circular(16)),
            alignment: Alignment.center,
            child: busy ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: sw.fg)) : AppIcon(ms('computer'), size: 24, color: sw.fg),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, 800, c.text, spacing: -0.2)),
                    ),
                    if (on) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(color: c.posTint, borderRadius: BorderRadius.circular(999)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(color: c.pos, shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 5),
                            Text('On', style: ts(11, 800, c.pos)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(text, style: ts(13, 500, warn ? c.warn : c.muted, height: 1.35)),
                if (action != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: GestureDetector(
                      onTap: action!.$2,
                      child: Text(action!.$1, style: ts(13, 700, c.link)),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.child});
  final int number;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text('$number', style: ts(13, 800, Colors.white)),
            ),
            const SizedBox(width: 10),
            Text(title, style: ts(15, 700, c.text)),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

class _PinBoxes extends StatelessWidget {
  const _PinBoxes({required this.pin});
  final String pin;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget box(String d) => Expanded(
      child: Container(
        height: 60,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: c.surface2,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        alignment: Alignment.center,
        child: Text(d, style: ts(28, 800, c.text)),
      ),
    );
    return Semantics(
      label: 'PIN ${pin.split('').join(' ')}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < pin.length; i++) ...[if (i == 3) const SizedBox(width: 12), box(pin[i])],
        ],
      ),
    );
  }
}

class _Points extends StatelessWidget {
  const _Points();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget point(String icon, Hue hue, String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          IconTile(icon: ms(icon), swatch: c.swatch(hue), size: 36, iconSize: 18, circle: true),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: ts(13, 500, c.text, height: 1.35))),
        ],
      ),
    );
    Widget line() => Padding(
      padding: const EdgeInsets.only(left: 66),
      child: Container(height: 1, color: c.border),
    );
    return KaasiCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          point('wifi', Hue.blue, 'Only devices on this Wi-Fi, with the PIN. Nothing goes to the internet.'),
          line(),
          point('visibility', Hue.purple, 'Keep Kaasi open on your phone. The screen stays on while a browser is connected.'),
          line(),
          point('schedule', Hue.orange, 'Turns itself off after 30 minutes with no browser using it.'),
        ],
      ),
    );
  }
}

class _TurnOffButton extends StatelessWidget {
  const _TurnOffButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      height: 54,
      child: Material(
        color: c.warn.withValues(alpha: 0.12),
        shape: StadiumBorder(side: BorderSide(color: c.warn.withValues(alpha: 0.35))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Center(child: Text('Turn off', style: ts(15, 700, c.warn))),
        ),
      ),
    );
  }
}

class _CopyAddress extends StatelessWidget {
  const _CopyAddress({required this.address});
  final String address;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      button: true,
      label: 'Copy $address',
      child: Material(
        color: c.surface2,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            await Clipboard.setData(ClipboardData(text: address));
            if (context.mounted) showToast(context, 'Address copied');
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(address.replaceFirst('http://', ''), maxLines: 1, style: ts(20, 800, c.text, spacing: -0.3)),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(999)),
                  child: Text('Copy', style: ts(13, 700, c.link)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
