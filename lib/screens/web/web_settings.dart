import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../data/kaasi_store.dart';
import '../../data/models.dart';
import '../../theme/kaasi_theme.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/common.dart' show showToast;
import '../../widgets/currency_picker.dart';
import '../../services/backup_control.dart';
import '../new_category_sheet.dart';
import '../your_data.dart';
import '../settings_screen.dart' show aboutKaasi, authorName, authorUrl, githubUrl, openLink, KaasiSwitch, weekStartOptions, setReminderOn, pickReminderTime, reminderTime;
import 'web_kit.dart';

class WebSettings extends StatefulWidget {
  const WebSettings({super.key});

  @override
  State<WebSettings> createState() => _WebSettingsState();
}

class _WebSettingsState extends State<WebSettings> {
  bool _income = false;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final mains = store.categoriesFor(income: _income);
    return WebPage(
      title: 'Settings',
      subtitle: 'Appearance, money and categories',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(
            title: 'Theme',
            note: switch (store.themeMode) {
              ThemeMode.system => 'Follows this computer.',
              ThemeMode.dark => 'Always dark.',
              _ => 'Always light.',
            },
            control: WebTabs<ThemeMode>(
              options: const {ThemeMode.system: 'System', ThemeMode.light: 'Light', ThemeMode.dark: 'Dark'},
              value: store.themeMode,
              onChanged: store.setThemeMode,
            ),
          ),
          if (store.palette != null) ...[
            const SizedBox(height: 14),
            _Row(
              title: 'Wallpaper colours',
              note: store.wallpaperColors ? "Kaasi takes its accent from your phone's wallpaper." : "Kaasi's own blue.",
              control: KaasiSwitch(value: store.wallpaperColors, onChanged: store.setWallpaperColors),
            ),
          ],
          const SizedBox(height: 14),
          _Row(
            title: 'Currency',
            note: 'Used for every amount',
            control: Material(
              color: c.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: c.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => pickCurrency(context),
                child: SizedBox(
                  width: 280,
                  height: 44,
                  child: Row(
                    children: [
                      const SizedBox(width: 10),
                      CurrencyBadge(store.currency, size: 24),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${store.currency.code} · ${store.currency.name} · ${store.currency.symbol}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(14, 600, c.text),
                        ),
                      ),
                      AppIcon(ms('keyboard_arrow_down'), size: 20, color: c.muted),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          _Row(
            title: 'Time format',
            note: 'How entry times are shown',
            control: WebTabs<bool>(options: const {false: '12-hour', true: '24-hour'}, value: store.use24h, onChanged: store.setUse24h),
          ),
          const SizedBox(height: 14),
          _Row(
            title: 'First day of the week',
            control: WebTabs<int>(options: weekStartOptions, value: store.weekStart, onChanged: store.setWeekStart),
          ),
          const SizedBox(height: 14),
          const _RemindersCard(),
          const SizedBox(height: 14),
          WebCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Categories', style: ts(16, 700, c.text))),
                    WebTabs<bool>(options: const {false: 'Expenses', true: 'Income'}, value: _income, onChanged: (v) => setState(() => _income = v)),
                    const SizedBox(width: 12),
                    WebButton(
                      label: 'New category',
                      icon: 'add',
                      onTap: () => showNewCategorySheet(context, income: _income),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                WebGrid(
                  minWidth: 260,
                  gap: 12,
                  fill: false,
                  children: [for (final m in mains) _CategoryCard(main: m, income: _income)],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _YourDataCard(),
          const SizedBox(height: 14),
          _Row(
            title: 'Web access',
            note: 'This page is served by the Kaasi app on your phone. Turn it off in the app to disconnect.',
            control: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(10)),
              child: Text(Uri.base.hasAuthority ? Uri.base.authority : 'This computer', style: ts(13, 700, c.text)),
            ),
          ),
          const SizedBox(height: 14),
          _Row(
            leading: const KaasiLogo(size: 44),
            title: 'About Kaasi',
            note: aboutKaasi,
            below: Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                WebLink('By $authorName', onTap: () => openLink(authorUrl)),
                WebLink('Source on GitHub', onTap: () => openLink(githubUrl)),
              ],
            ),
            control: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (_, snap) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(999)),
                child: Text(snap.hasData ? 'v${snap.data!.version}' : 'v…', style: ts(12, 700, c.link)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RemindersCard extends StatelessWidget {
  const _RemindersCard();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    Widget line(String title, String note, Widget control) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(14, 700, c.text)),
                const SizedBox(height: 2),
                Text(note, style: ts(13, 500, c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          control,
        ],
      ),
    );
    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Reminders', style: ts(16, 700, c.text)),
          const SizedBox(height: 3),
          Text('Notifications come on your phone, if Kaasi is allowed to notify there.', style: ts(13, 500, c.muted)),
          const SizedBox(height: 6),
          line('Morning check', 'Once a day, Kaasi lists your balances and asks if they still match.', KaasiSwitch(value: store.morningCheck, onChanged: store.setMorningCheck)),
          for (final k in ReminderKind.values) ...[
            Container(height: 1, color: c.border),
            line(
              k.label,
              k.note,
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (k.timed) ...[
                    WebButton(label: reminderTime(store, store.reminders[k]!), icon: 'schedule', onTap: () => pickReminderTime(context, k)),
                    const SizedBox(width: 10),
                  ],
                  KaasiSwitch(value: store.reminders[k]!.on, onChanged: (v) => setReminderOn(context, k, v)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, this.note, required this.control, this.leading, this.below});
  final String title;
  final String? note;
  final Widget control;
  final Widget? leading;

  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return WebCard(
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, 700, c.text)),
                if (note != null) ...[const SizedBox(height: 3), Text(note!, style: ts(13, 500, c.muted))],
                if (below != null) ...[const SizedBox(height: 10), below!],
              ],
            ),
          ),
          const SizedBox(width: 16),
          control,
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.main, required this.income});
  final Category main;
  final bool income;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<KaasiStore>();
    final c = context.c;
    final m = main;
    final subs = store.subcategoriesOf(m.id);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              WebIcon(m.icon, m.hue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, 700, c.text)),
              ),
              WebLink('Edit', onTap: () => showEditCategorySheet(context, m)),
            ],
          ),
          if (subs.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in subs)
                  Tooltip(
                    message: 'Edit ${s.name}',
                    child: Material(
                      color: c.surface,
                      shape: StadiumBorder(side: BorderSide(color: c.border)),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => showEditCategorySheet(context, s),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(s.icon, size: 14, color: c.swatch(s.hue).fg),
                              const SizedBox(width: 5),
                              Text(s.name, style: ts(12, 600, c.text)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const Spacer(),
          const SizedBox(height: 8),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => showNewCategorySheet(context, income: income, parent: m),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(ms('add'), size: 15, color: c.link),
                  const SizedBox(width: 4),
                  Text('Sub-category', style: ts(12, 700, c.link)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The backup file's place is chosen on the phone.
class _YourDataCard extends StatefulWidget {
  const _YourDataCard();

  @override
  State<_YourDataCard> createState() => _YourDataCardState();
}

class _YourDataCardState extends State<_YourDataCard> {
  late final BackupControl _backup = BackupControl.of(context.read<KaasiStore>());
  BackupStatus? _status;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _run(_backup.status);
  }

  Future<void> _run(Future<BackupStatus?> Function() job, {String? done}) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final s = await job();
      if (!mounted) return;
      if (s != null) _status = s;
      if (s?.lastError != null) {
        showToast(context, s!.lastError!);
      } else if (done != null) {
        showToast(context, done);
      }
    } catch (_) {
      if (mounted) showToast(context, "The phone didn't answer. Is Kaasi still open on it?");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _setOn(bool on) async {
    final s = _status ?? const BackupStatus();
    if (on && !s.hasPlace) return showToast(context, 'First choose where to keep the backup, on the phone: Settings › Your data.');
    await _run(() => _backup.setSchedule(on: on, hour: s.hour, minute: s.minute));
  }

  Future<void> _pickTime() async {
    final s = _status ?? const BackupStatus();
    final t = await pickBackupTime(context, s);
    if (t != null) await _run(() => _backup.setSchedule(on: s.on, hour: t.hour, minute: t.minute));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final s = _status;
    Widget line(String title, String note, Widget control, {Color? noteColor}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(14, 700, c.text)),
                const SizedBox(height: 2),
                Text(note, style: ts(13, 500, noteColor ?? c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          control,
        ],
      ),
    );
    Widget rule() => Container(height: 1, color: c.border);
    final where = s == null || !s.hasPlace ? 'No backup file chosen yet (choose it on the phone)' : '${s.fileName}${s.folder == null ? '' : ' · ${s.folder}'}';

    return WebCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your data', style: ts(16, 700, c.text)),
          const SizedBox(height: 3),
          Text('Everything stays on your phone only.', style: ts(13, 500, c.muted)),
          const SizedBox(height: 6),
          line(
            'Auto backup',
            s == null
                ? 'Asking the phone…'
                : [
                    where,
                    backupLine(store, s),
                    if (s.on && !s.exact) 'May run up to an hour late: allow exact time in the phone\'s Settings › Your data',
                  ].where((x) => x.isNotEmpty).join(' · '),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                WebButton(label: s == null ? '…' : backupTime(store, s), icon: 'schedule', onTap: s == null || _working ? null : _pickTime),
                const SizedBox(width: 10),
                Switch(
                  value: s?.on ?? false,
                  onChanged: s == null || _working ? null : _setOn,
                  activeTrackColor: c.accent,
                  activeThumbColor: Colors.white,
                  inactiveTrackColor: c.track,
                  inactiveThumbColor: c.muted,
                  trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                ),
              ],
            ),
            noteColor: s?.lastError != null ? c.warn : null,
          ),
          rule(),
          line(
            'Back up',
            'Write the phone\'s backup file now, or save a copy on this computer.',
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                WebButton(
                  label: _working ? 'Working…' : 'Back up now',
                  onTap: s == null || !s.hasPlace || _working ? null : () => _run(_backup.backupNow, done: 'The phone backed up.'),
                ),
                const SizedBox(width: 10),
                WebButton(label: 'Download a copy', icon: 'download', onTap: () => downloadBackup(context)),
              ],
            ),
          ),
          rule(),
          line(
            'Restore from backup',
            'A Kaasi backup (.json) or an Excel file (.xlsx). It replaces everything.',
            WebButton(label: 'Restore…', icon: 'settings_backup_restore', onTap: () => restoreFromFile(context)),
          ),
          rule(),
          line('Export entries', 'Every entry as a CSV file for Excel or Sheets.', WebButton(label: 'Export CSV', icon: 'description', onTap: () => exportEntries(context))),
          rule(),
          line('Delete all data', 'Removes every account, entry and category from the phone. Kaasi starts again from setup.', DeleteAllButton(backup: s)),
        ],
      ),
    );
  }
}
