import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:kaasi/widgets/app_icon.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../data/models.dart';
import '../theme/kaasi_theme.dart';
import '../platform/platform.dart';
import '../services/notification_capture.dart';
import '../services/phone_system.dart';
import '../widgets/common.dart';
import 'categories_screen.dart';
import 'your_data.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final cur = store.currency;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Text('Settings', style: ts(26, 800, c.text, spacing: -0.6)),
              ],
            ),
            const SizedBox(height: 22),
            const SectionLabel('Preferences'),
            const SizedBox(height: 10),
            KaasiCard(
              padding: const EdgeInsets.all(16),
              radius: 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Theme', style: ts(15, 700, c.text)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (final (mode, label) in [(ThemeMode.system, 'System'), (ThemeMode.light, 'Light'), (ThemeMode.dark, 'Dark')]) ...[
                        if (mode != ThemeMode.system) const SizedBox(width: 10),
                        Expanded(
                          child: _ThemeOption(mode: mode, label: label, selected: store.themeMode == mode, onTap: () => store.setThemeMode(mode)),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(switch (store.themeMode) {
                    ThemeMode.system => 'Follows your phone setting.',
                    ThemeMode.dark => 'Always dark.',
                    _ => 'Always light.',
                  }, style: ts(12, 500, c.muted)),
                  // Android 12 and later only.
                  if (store.palette != null) ...[
                    const _Rule(),
                    SwitchRow(
                      title: 'Wallpaper colours',
                      note: store.wallpaperColors ? 'Kaasi takes its accent from your wallpaper.' : "Kaasi's own blue.",
                      value: store.wallpaperColors,
                      onChanged: store.setWallpaperColors,
                    ),
                  ],
                  const _Rule(),
                  Text('Time format', style: ts(15, 700, c.text)),
                  const SizedBox(height: 12),
                  const _TimeFormatPicker(),
                  const _Rule(),
                  Text('First day of the week', style: ts(15, 700, c.text)),
                  const SizedBox(height: 12),
                  Segmented<int>(options: weekStartOptions, value: store.weekStart, onChanged: store.setWeekStart),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const SectionLabel('General'),
            const SizedBox(height: 10),
            KaasiCard(
              padding: EdgeInsets.zero,
              radius: 24,
              child: Column(
                children: [
                  _SettingsRow(
                    leading: IconTile(icon: ms('category'), swatch: c.swatch(Hue.purple), size: 40, iconSize: 20, circle: true),
                    title: 'Categories',
                    subtitle: 'Rename, recolour or archive',
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CategoriesScreen())),
                  ),
                  const _RowDivider(),
                  _SettingsRow(leading: _Flag(cur.flag), title: 'Currency', subtitle: '${cur.code} · ${cur.name} · ${cur.symbol}', onTap: () => _pickCurrency(context)),
                  // Notifications are read on the phone only.
                  if (!isBrowser) ...[const _RowDivider(), const _SmartCaptureRow()],
                ],
              ),
            ),
            if (!isBrowser && store.mutedApps.isNotEmpty) ...[const SizedBox(height: 10), const _MutedAppsCard()],
            if (!isBrowser) ...[const SizedBox(height: 18), const SectionLabel('Bill scanning'), const SizedBox(height: 10), const BillScanTile()],
            const SizedBox(height: 18),
            const SectionLabel('Reminders'),
            const SizedBox(height: 10),
            const _RemindersCard(),
            const SizedBox(height: 18),
            if (!isBrowser) ...[const SectionLabel('Privacy'), const SizedBox(height: 10), const AppLockTile(), const SizedBox(height: 18)],
            const SectionLabel('Your data'),
            const SizedBox(height: 10),
            const YourDataSection(),
            if (!isBrowser) ...[const SizedBox(height: 18), const SectionLabel('Connectivity'), const SizedBox(height: 10), const BrowserAccessTile()],
            const SizedBox(height: 18),
            const SectionLabel('About'),
            const SizedBox(height: 10),
            const _AboutCard(),
          ],
        ),
      ),
    );
  }

  void _pickCurrency(BuildContext context) {
    final store = context.read<KaasiStore>();
    var query = '';
    showKaasiSheet(context, (ctx) {
      final c = ctx.c;
      return StatefulBuilder(
        builder: (ctx, set) {
          final list = currencies.where((x) => query.isEmpty || '${x.code} ${x.name}'.toLowerCase().contains(query.toLowerCase())).toList();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Currency', style: ts(19, 800, c.text)),
              const SizedBox(height: 12),
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: c.surface2,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: c.border),
                ),
                child: Row(
                  children: [
                    AppIcon(ms('search'), size: 18, color: c.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        onChanged: (v) => set(() => query = v),
                        style: ts(15, 500, c.text),
                        decoration: InputDecoration(border: InputBorder.none, hintText: 'Search country or currency', hintStyle: ts(15, 500, c.muted)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              for (final x in list)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: _Flag(x.flag),
                  title: Text(x.name, style: ts(15, 700, c.text)),
                  subtitle: Text('${x.code} · ${x.symbol}', style: ts(12, 500, c.muted)),
                  trailing: store.currencyCode == x.code ? AppIcon(ms('check'), color: c.link) : null,
                  onTap: () {
                    store.setCurrency(x.code);
                    Navigator.of(ctx).pop();
                  },
                ),
            ],
          );
        },
      );
    });
  }
}

const weekStartOptions = {DateTime.monday: 'Monday', DateTime.saturday: 'Saturday', DateTime.sunday: 'Sunday'};

/// Turning a reminder on first asks Android for permission to notify.
Future<void> setReminderOn(BuildContext context, ReminderKind k, bool on) async {
  final store = context.read<KaasiStore>();
  if (on && !isBrowser && !await PhoneSystem.askToNotify()) {
    if (!context.mounted) return;
    showToast(context, 'Kaasi needs permission to notify. Turn it on in Android settings, then try again.');
    PhoneSystem.openNotificationSettings();
    return;
  }
  store.setReminder(k, on: on);
}

Future<void> pickReminderTime(BuildContext context, ReminderKind k) async {
  final store = context.read<KaasiStore>();
  final r = store.reminders[k]!;
  final t = await pickKaasiTime(context, hour: r.hour, minute: r.minute, help: '${k.label} at');
  if (t != null) store.setReminder(k, minutes: t.hour * 60 + t.minute);
}

String reminderTime(KaasiStore store, Reminder r) => store.time(DateTime(2000, 1, 1, r.hour, r.minute));

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Container(height: 1, color: context.c.border),
  );
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, required this.note, required this.value, required this.onChanged, this.trailing});
  final String title;
  final String note;
  final bool value;
  final ValueChanged<bool> onChanged;

  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, 700, c.text)),
                const SizedBox(height: 2),
                Text(note, style: ts(12, 500, c.muted)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          const SizedBox(width: 6),
          KaasiSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class KaasiSwitch extends StatelessWidget {
  const KaasiSwitch({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Switch(
      value: value,
      onChanged: onChanged,
      activeTrackColor: c.accent,
      activeThumbColor: Colors.white,
      inactiveTrackColor: c.track,
      inactiveThumbColor: c.muted,
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    );
  }
}

class _RemindersCard extends StatelessWidget {
  const _RemindersCard();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    return KaasiCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchRow(
            title: 'Morning check',
            note: 'Once a day, Kaasi lists your balances and asks if they still match.',
            value: store.morningCheck,
            onChanged: store.setMorningCheck,
          ),
          for (final k in ReminderKind.values) ...[
            const _Rule(),
            SwitchRow(
              title: k.label,
              note: k.note,
              value: store.reminders[k]!.on,
              onChanged: (v) => setReminderOn(context, k, v),
              trailing: !k.timed
                  ? null
                  : Semantics(
                      button: true,
                      label: '${k.label} time',
                      child: Material(
                        color: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: c.border, width: 1.5),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => pickReminderTime(context, k),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            child: Text(reminderTime(store, store.reminders[k]!), style: ts(14, 700, store.reminders[k]!.on ? c.text : c.muted)),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({required this.mode, required this.label, required this.selected, required this.onTap});
  final ThemeMode mode;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget half(bool dark) {
      final bg = dark ? const Color(0xFF0B0C10) : const Color(0xFFF3F3F7);
      final card = dark ? const Color(0xFF1E2028) : Colors.white;
      final line = dark ? const Color(0xFF33353F) : const Color(0xFFD9D9E3);
      return Expanded(
        child: Container(
          color: bg,
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 14,
                decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(height: 5),
              FractionallySizedBox(
                widthFactor: 0.7,
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)),
                ),
              ),
              const SizedBox(height: 5),
              FractionallySizedBox(
                widthFactor: 0.5,
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Semantics(
      selected: selected,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: c.surface2,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? c.link : Colors.transparent, width: 2),
          ),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 64,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [half(mode == ThemeMode.dark), half(mode != ThemeMode.light)]),
                ),
              ),
              const SizedBox(height: 8),
              Text(label, style: ts(13, 700, c.text)),
            ],
          ),
        ),
      ),
    );
  }
}

const aboutKaasi =
    'Kaasi is a free, open-source, local-first personal finance app designed to help you track, organize, and understand your finances while keeping your financial data on your device.';
const authorName = 'Sameera Madushan';
const authorUrl = 'https://sameeramperera.me';
const githubUrl = 'https://github.com/sameeramperera/Kaasi';

void openLink(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// A hairline edge so light flags show on white cards.
class _Flag extends StatelessWidget {
  const _Flag(this.asset);
  final String asset;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: context.c.border),
    ),
    child: ClipOval(child: SvgPicture.asset(asset, width: 40, height: 40, fit: BoxFit.cover, excludeFromSemantics: true)),
  );
}

class _TimeFormatPicker extends StatefulWidget {
  const _TimeFormatPicker();

  @override
  State<_TimeFormatPicker> createState() => _TimeFormatPickerState();
}

class _TimeFormatPickerState extends State<_TimeFormatPicker> {
  Timer? _timer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _tickAtNextMinute();
  }

  void _tickAtNextMinute() {
    _timer = Timer(Duration(seconds: 60 - DateTime.now().second), () {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      _tickAtNextMinute();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    return Segmented<bool>(
      options: const {false: '12-hour', true: '24-hour'},
      subtitles: {false: DateFormat('h:mm a').format(_now), true: DateFormat('HH:mm').format(_now)},
      value: store.use24h,
      height: 50,
      onChanged: store.setUse24h,
    );
  }
}

class _AboutCard extends StatelessWidget {
  const _AboutCard();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget row(String icon, String title, String? sub, VoidCallback onTap, {String trailing = 'chevron_right'}) => Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: IconTile(icon: ms(icon), swatch: Swatch(c.text, c.surface2), size: 36, iconSize: 18, circle: true),
        title: Text(title, style: ts(15, 700, c.text)),
        subtitle: sub == null ? null : Text(sub, style: ts(12, 500, c.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: AppIcon(ms(trailing), size: 16, color: c.muted),
        onTap: onTap,
      ),
    );

    return KaasiCard(
      padding: EdgeInsets.zero,
      radius: 24,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Row(
              children: [
                const KaasiLogo(size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Kaasi', style: ts(22, 800, c.text, spacing: -0.4)),
                      const SizedBox(height: 2),
                      Text('Make every cent count.', style: ts(13, 500, c.muted)),
                    ],
                  ),
                ),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (_, snap) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(999)),
                    child: Text(snap.hasData ? 'v${snap.data!.version}' : 'v…', style: ts(12, 700, c.link)),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Text(aboutKaasi, style: ts(13, 500, c.muted, height: 1.4)),
          ),
          Container(height: 1, color: c.border),
          row('person', 'By $authorName', authorUrl.replaceFirst('https://', ''), () => openLink(authorUrl), trailing: 'open_in_new'),
          row('code', 'Source on GitHub', githubUrl.replaceFirst('https://', ''), () => openLink(githubUrl), trailing: 'open_in_new'),
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.leading, required this.title, required this.subtitle, required this.onTap, this.status, this.statusColor});
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? status;
  final Color? statusColor;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ts(15, 700, c.text)),
                    const SizedBox(height: 2),
                    Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, 500, c.muted)),
                  ],
                ),
              ),
              if (status != null) ...[const SizedBox(width: 8), Text(status!, style: ts(13, 700, statusColor ?? c.muted))],
              const SizedBox(width: 8),
              AppIcon(ms('chevron_right'), size: 18, color: c.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 70),
    child: Container(height: 1, color: context.c.border),
  );
}

class _SmartCaptureRow extends StatefulWidget {
  const _SmartCaptureRow();

  @override
  State<_SmartCaptureRow> createState() => _SmartCaptureRowState();
}

class _SmartCaptureRowState extends State<_SmartCaptureRow> with WidgetsBindingObserver {
  bool? _on;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final on = await NotificationCapture.isEnabled();
    if (mounted) setState(() => _on = on);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final on = _on ?? false;
    return _SettingsRow(
      leading: IconTile(icon: ms('inbox'), swatch: c.swatch(on ? Hue.green : Hue.gray), size: 40, iconSize: 20, circle: true),
      title: 'Smart capture',
      subtitle: 'Detect transactions automatically',
      status: on ? 'On' : 'Off',
      statusColor: on ? c.pos : c.muted,
      onTap: NotificationCapture.openSettings,
    );
  }
}

class _MutedAppsCard extends StatelessWidget {
  const _MutedAppsCard();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    return KaasiCard(
      padding: EdgeInsets.zero,
      radius: 24,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text('Smart capture skips', style: ts(12, 700, c.muted)),
            ),
            for (final app in store.mutedApps)
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                title: Text(app, style: ts(14, 600, c.text)),
                trailing: Text('Read again', style: ts(13, 700, c.link)),
                onTap: () => store.unmuteApp(app),
              ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}
