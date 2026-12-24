import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import 'settings_screen.dart' show KaasiSwitch;

/// The fingerprint or the phone's own screen lock.
abstract final class AppLock {
  static const _system = MethodChannel('kaasi/system');
  static final _auth = LocalAuthentication();

  /// Android 9 and later, with a fingerprint or screen lock set up.
  static Future<bool> available() async {
    try {
      return (await _system.invokeMethod<bool>('canLock') ?? false) && await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> check(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
    } catch (_) {
      return false;
    }
  }
}

/// Covers Kaasi until the person unlocks it, when App lock is on. Asks once, as the app starts.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child});
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  late bool _locked = context.read<KaasiStore>().appLock;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_asking) return;
    setState(() => _asking = true);
    final ok = await AppLock.check('Authenticate using your biometric credentials');
    if (mounted) {
      setState(() {
        _asking = false;
        if (ok) _locked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_locked) return widget.child;
    final c = context.c;
    return Stack(
      children: [
        // Built but hidden, so it's ready the moment it unlocks.
        Offstage(child: widget.child),
        Positioned.fill(
          child: Material(
            color: c.bg,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconTile(icon: ms('lock'), swatch: c.swatch(Hue.blue), size: 72, iconSize: 34, circle: true),
                    const SizedBox(height: 18),
                    Text('Kaasi is locked', style: ts(22, 800, c.text)),
                    const SizedBox(height: 6),
                    Text('Use your fingerprint or screen lock to open it.', textAlign: TextAlign.center, style: ts(14, 500, c.muted)),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: 220,
                      child: PillButton(label: 'Unlock', icon: ms('fingerprint'), onTap: _asking ? null : _unlock),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Settings: turning the lock on or off asks for the fingerprint first.
class AppLockTile extends StatefulWidget {
  const AppLockTile({super.key});

  @override
  State<AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<AppLockTile> {
  bool? _available;

  @override
  void initState() {
    super.initState();
    AppLock.available().then((v) => mounted ? setState(() => _available = v) : null);
  }

  Future<void> _toggle(KaasiStore store, bool on) async {
    final ok = await AppLock.check(on ? 'Turn on App lock' : 'Turn off App lock');
    if (!mounted) return;
    if (!ok) return showToast(context, on ? 'App lock stays off.' : 'App lock stays on.');
    store.setAppLock(on);
    showToast(context, on ? 'Kaasi will ask for your fingerprint when it opens.' : 'App lock is off.');
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final can = _available ?? false;
    return KaasiCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      radius: 24,
      child: Row(
        children: [
          IconTile(icon: ms('fingerprint'), swatch: c.swatch(store.appLock ? Hue.green : Hue.blue), size: 40, iconSize: 20, circle: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('App lock', style: ts(15, 700, c.text)),
                const SizedBox(height: 2),
                Text(_available == false ? 'Needs Android 9 or later with a fingerprint or screen lock' : 'Ask for your fingerprint when Kaasi opens', style: ts(12, 500, c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Opacity(
            opacity: can ? 1 : 0.4,
            child: IgnorePointer(
              ignoring: !can,
              child: KaasiSwitch(value: store.appLock, onChanged: (v) => _toggle(store, v)),
            ),
          ),
        ],
      ),
    );
  }
}
