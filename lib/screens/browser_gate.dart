import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app.dart';
import '../data/kaasi_store.dart';
import '../data/remote_storage.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/common.dart';
import '../widgets/app_icon.dart';

/// The key is kept so a reload skips the PIN while the phone still serves.
class BrowserGate extends StatefulWidget {
  const BrowserGate({super.key});

  @override
  State<BrowserGate> createState() => _BrowserGateState();
}

class _BrowserGateState extends State<BrowserGate> {
  final _pin = TextEditingController();
  final _theme = KaasiStore();
  KaasiStore? _store;
  RemoteStorage? _remote;
  bool _busy = true;
  String? _error;

  Uri get _phone => Uri.base.replace(path: '/', query: '', fragment: '');

  @override
  void initState() {
    super.initState();
    _theme.loadSettings();
    _resume();
  }

  @override
  void dispose() {
    _pin.dispose();
    _remote?.close();
    super.dispose();
  }

  Future<void> _resume() async {
    final p = await SharedPreferences.getInstance();
    final token = p.getString('lanToken');
    if (token != null) {
      try {
        await _open(token);
        return;
      } catch (_) {
        await p.remove('lanToken');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    final pin = _pin.text.replaceAll(RegExp(r'\D'), '');
    if (pin.length != 6) return setState(() => _error = 'The PIN has 6 digits.');
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await RemoteStorage.login(_phone, pin);
      await (await SharedPreferences.getInstance()).setString('lanToken', token);
      await _open(token);
    } on LoginFailed catch (e) {
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      setState(() {
        _busy = false;
        _error = "Couldn't load your data: $e";
      });
    }
  }

  Future<void> _open(String token) async {
    final remote = RemoteStorage(_phone, token);
    await remote.fetch();
    final store = KaasiStore(db: remote);
    await store.loadSettings();
    await store.loadData();
    store.applySharedSettings(remote.settings);
    store.setPalette(remote.palette);
    store.pushSettings = remote.saveSettings;
    // Send this browser's own changes first, then read again.
    remote.watch(
      onPhoneChanged: () async {
        await store.flush();
        await remote.refresh();
        await store.loadData();
        store.applySharedSettings(remote.settings);
        store.setPalette(remote.palette);
      },
    );
    if (!mounted) return remote.close();
    setState(() {
      _remote = remote;
      _store = store;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) {
      return ChangeNotifierProvider.value(
        value: store,
        child: KaasiApp(online: _remote!.online),
      );
    }
    return ListenableBuilder(
      listenable: _theme,
      builder: (context, _) => MaterialApp(
        title: 'Kaasi',
        debugShowCheckedModeBanner: false,
        themeMode: _theme.themeMode,
        theme: buildTheme(KaasiColors.light),
        darkTheme: buildTheme(KaasiColors.dark),
        home: Builder(builder: _pinPage),
      ),
    );
  }

  Widget _pinPage(BuildContext context) {
    final c = context.c;
    return Scaffold(
      backgroundColor: c.bg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: _busy
                ? const CircularProgressIndicator()
                : KaasiCard(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const KaasiLogo(size: 44),
                            const SizedBox(width: 12),
                            Text('Kaasi', style: ts(28, 800, c.text, spacing: -0.6)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text('Enter the PIN shown on your phone, under Settings → Use in browser.', style: ts(14, 500, c.muted, height: 1.4)),
                        const SizedBox(height: 20),
                        TextField(
                          controller: _pin,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                          textAlign: TextAlign.center,
                          style: ts(30, 800, c.text, spacing: 8),
                          decoration: InputDecoration(
                            hintText: '••••••',
                            filled: true,
                            fillColor: c.surface2,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
                          ),
                          onSubmitted: (_) => _submit(),
                        ),
                        if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: ts(13, 600, c.warn, height: 1.4))],
                        const SizedBox(height: 20),
                        PillButton(label: 'Open', onTap: _submit),
                        const SizedBox(height: 14),
                        Text('Your data stays on your phone and this Wi-Fi.', style: ts(12, 500, c.muted)),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
