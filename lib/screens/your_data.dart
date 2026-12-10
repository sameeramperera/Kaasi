import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/entries_csv.dart';
import '../data/kaasi_data.dart';
import '../data/kaasi_store.dart';
import '../platform/platform.dart';
import '../services/backup_control.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';

/// '' before the first backup.
String backupLine(KaasiStore store, BackupStatus s) {
  if (s.lastError != null) return 'Last try failed: ${s.lastError}';
  final at = s.lastAt;
  if (at == null) return '';
  return 'Last backup: ${dayAndTime(store, at)}';
}

String dayAndTime(KaasiStore store, DateTime at) => '${dayLabel(at, otherYear: 'd MMM yyyy')}, ${store.time(at)}';

String backupTime(KaasiStore store, BackupStatus s) => store.time(DateTime(2000, 1, 1, s.hour, s.minute));

Future<TimeOfDay?> pickBackupTime(BuildContext context, BackupStatus s) => pickKaasiTime(context, hour: s.hour, minute: s.minute, help: 'Back up every day at');

/// A time picker in Kaasi's colours and time format.
Future<TimeOfDay?> pickKaasiTime(BuildContext context, {required int hour, required int minute, required String help}) {
  final store = context.read<KaasiStore>();
  return showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: hour, minute: minute),
    helpText: help,
    builder: (ctx, child) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: store.use24h),
      child: Theme(
        data: Theme.of(ctx).copyWith(
          timePickerTheme: TimePickerThemeData(
            backgroundColor: ctx.c.surface,
            dialBackgroundColor: ctx.c.surface2,
            hourMinuteColor: ctx.c.surface2,
            dayPeriodColor: ctx.c.accentTint,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          ),
        ),
        child: child!,
      ),
    ),
  );
}

Future<void> exportEntries(BuildContext context) async {
  final store = context.read<KaasiStore>();
  if (store.entries.isEmpty) return showToast(context, 'There are no entries to export yet.');
  final name = 'Kaasi entries ${DateFormat('yyyy-MM-dd').format(DateTime.now())}.csv';
  try {
    final saved = await saveDataFile(name, 'text/csv', utf8.encode(entriesCsv(store, store.entries)));
    if (saved && context.mounted) showToast(context, '${store.entries.length} entries saved to "$name".');
  } catch (_) {
    if (context.mounted) showToast(context, "The file couldn't be saved. Try another place.");
  }
}

/// Same format as the phone writes.
Future<void> downloadBackup(BuildContext context) async {
  final store = context.read<KaasiStore>();
  final name = 'Kaasi backup ${DateFormat('yyyy-MM-dd').format(DateTime.now())}.json';
  await saveDataFile(name, 'application/json', utf8.encode(store.snapshot.encode()));
  if (context.mounted) showToast(context, 'Backup saved as "$name".');
}

Future<void> restoreFromFile(BuildContext context) async {
  final store = context.read<KaasiStore>();
  ({String name, Uint8List bytes})? picked;
  try {
    picked = await pickDataFile();
  } catch (_) {
    if (context.mounted) showToast(context, "That file couldn't be opened.");
    return;
  }
  if (picked == null || !context.mounted) return;
  DataFile file;
  try {
    file = DataFile.read(picked.name, picked.bytes);
  } on FormatException catch (e) {
    await _tell(context, "Can't restore this file", e.message);
    return;
  }
  if (!context.mounted) return;
  final go = await showKaasiSheet<bool>(context, (ctx) => _RestorePreview(file: file, fileName: picked!.name));
  if (go != true || !context.mounted) return;
  final done = await _busy(context, 'Restoring…', () => store.restore(file.data));
  if (!context.mounted) return;
  if (done) {
    final d = file.data;
    showToast(context, 'Restored ${d.entries.length} entries and ${d.accounts.where((a) => !a.isLoan).length} accounts.');
  } else {
    await _tell(context, 'Nothing was changed', "The restore didn't finish, so Kaasi kept your data as it was. Try again.");
  }
}

Future<void> confirmDeleteAll(BuildContext context, {BackupStatus? backup}) async {
  final store = context.read<KaasiStore>();
  final last = backup?.lastAt;
  final sure = await showKaasiSheet<bool>(context, (ctx) {
    final c = ctx.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Delete all data?', style: ts(20, 800, c.text)),
        const SizedBox(height: 8),
        Text(
          'Every account, entry, loan and category you made is deleted${isBrowser ? ' from your phone' : ''}, '
          'and Kaasi starts again from setup. Theme, currency and time format stay. This can\'t be undone.',
          style: ts(14, 500, c.muted, height: 1.4),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(14)),
          child: Row(
            children: [
              AppIcon(ms(last == null ? 'warning' : 'history'), size: 18, color: last == null ? c.warn : c.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  last == null ? 'You have no backup to bring it back from.' : 'Your last backup is from ${dayAndTime(store, last)}.',
                  style: ts(13, 600, last == null ? c.warn : c.text),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: PillButton(label: 'Keep it', primary: false, onTap: () => Navigator.of(ctx).pop(false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _DangerButton(label: 'Delete everything', onTap: () => Navigator.of(ctx).pop(true)),
            ),
          ],
        ),
      ],
    );
  });
  if (sure != true || !context.mounted) return;
  final done = await _busy(context, 'Deleting…', store.deleteAll);
  if (!done && context.mounted) showToast(context, "Couldn't delete everything. Nothing was changed.");
}

Future<bool> _busy(BuildContext context, String label, Future<void> Function() job) async {
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => PopScope(
      canPop: false,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
          decoration: BoxDecoration(color: ctx.c.surface, borderRadius: BorderRadius.circular(22)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 3, color: ctx.c.link)),
              const SizedBox(width: 14),
              Text(label, style: ts(15, 700, ctx.c.text, height: 1).copyWith(decoration: TextDecoration.none)),
            ],
          ),
        ),
      ),
    ),
  );
  var ok = true;
  try {
    await job();
  } catch (_) {
    ok = false;
  }
  nav.pop();
  return ok;
}

Future<void> _tell(BuildContext context, String title, String message) => showKaasiSheet<void>(context, (ctx) {
  final c = ctx.c;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(title, style: ts(19, 800, c.text)),
      const SizedBox(height: 8),
      Text(message, style: ts(14, 500, c.muted, height: 1.4)),
      const SizedBox(height: 16),
      PillButton(label: 'OK', onTap: () => Navigator.of(ctx).pop()),
    ],
  );
});

class _RestorePreview extends StatelessWidget {
  const _RestorePreview({required this.file, required this.fileName});
  final DataFile file;
  final String fileName;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final d = file.data;
    final accounts = d.accounts.where((a) => !a.isLoan).length;
    final loans = d.accounts.where((a) => a.isLoan).length;
    final cats = d.categories.length;
    Widget count(String icon, int n, String what) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          AppIcon(ms(icon), size: 18, color: c.muted),
          const SizedBox(width: 10),
          Text('$n', style: ts(15, 800, c.text)),
          const SizedBox(width: 6),
          Text(what, style: ts(14, 500, c.muted)),
        ],
      ),
    );
    final notes = file.notes;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(file.fromSpreadsheet ? 'Bring in this spreadsheet?' : 'Restore this backup?', style: ts(20, 800, c.text)),
        const SizedBox(height: 4),
        Text(
          d.created != null && !file.fromSpreadsheet ? '$fileName · made ${dayAndTime(store, d.created!)}' : fileName,
          style: ts(13, 500, c.muted),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
          child: Column(
            children: [
              count('receipt_long', d.entries.length, d.entries.length == 1 ? 'entry' : 'entries'),
              count('account_balance', accounts, accounts == 1 ? 'account' : 'accounts'),
              if (loans > 0) count('handshake', loans, loans == 1 ? 'loan' : 'loans'),
              if (cats > 0) count('category', cats, cats == 1 ? 'category of your own or changed' : 'categories of your own or changed'),
            ],
          ),
        ),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Read with ${notes.length} ${notes.length == 1 ? 'note' : 'notes'}:', style: ts(13, 700, c.text)),
          const SizedBox(height: 4),
          for (final n in notes.take(4))
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text('· $n', style: ts(12, 500, c.muted, height: 1.35)),
            ),
          if (notes.length > 4) Text('· and ${notes.length - 4} more', style: ts(12, 500, c.muted)),
        ],
        const SizedBox(height: 12),
        Text(
          store.entries.isEmpty && store.accounts.isEmpty
              ? 'It takes the place of the setup you have now.'
              : 'It replaces everything Kaasi has now: ${store.entries.length} entries and ${store.accounts.where((a) => !a.isLoan).length} accounts.',
          style: ts(13, 600, c.warn, height: 1.4),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: PillButton(label: 'Cancel', primary: false, onTap: () => Navigator.of(context).pop(false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: PillButton(label: 'Replace my data', onTap: () => Navigator.of(context).pop(true)),
            ),
          ],
        ),
      ],
    );
  }
}

class _CardButton extends StatelessWidget {
  const _CardButton({required this.label, required this.icon, required this.onTap});
  final String label;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      height: 54,
      child: DecoratedBox(
        decoration: ShapeDecoration(shape: const StadiumBorder(), shadows: c.shadow),
        child: Material(
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.border)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(ms(icon), size: 18, color: c.text),
                const SizedBox(width: 8),
                Text(label, style: ts(15, 700, c.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.label, required this.onTap, this.outlined = false, this.height = 54});
  final String label;
  final VoidCallback onTap;
  final bool outlined;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      height: height,
      child: Material(
        color: outlined ? Colors.transparent : c.warn,
        shape: StadiumBorder(side: outlined ? BorderSide(color: c.warn.withValues(alpha: 0.45)) : BorderSide.none),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Center(child: Text(label, style: ts(15, 700, outlined ? c.warn : Colors.white))),
        ),
      ),
    );
  }
}

class YourDataSection extends StatefulWidget {
  const YourDataSection({super.key});

  @override
  State<YourDataSection> createState() => _YourDataSectionState();
}

class _YourDataSectionState extends State<YourDataSection> with WidgetsBindingObserver {
  late final BackupControl _backup = BackupControl.of(context.read<KaasiStore>());
  BackupStatus? _status;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The daily backup may have run in the background.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      final s = await _backup.status();
      if (mounted) setState(() => _status = s);
    } catch (_) {
      if (mounted) setState(() => _status = const BackupStatus());
    }
  }

  Future<void> _run(Future<BackupStatus?> Function() job, {String? done}) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final s = await job();
      if (!mounted) return;
      if (s != null) _status = s;
      if (done != null && s != null && s.lastError == null) showToast(context, done);
      if (s?.lastError != null) showToast(context, s!.lastError!);
    } catch (_) {
      if (mounted) showToast(context, "Couldn't reach the backup. Try again.");
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _toggle(bool on) async {
    final s = _status ?? const BackupStatus();
    if (on && !s.hasPlace) {
      // Turning it on starts with choosing the file.
      await _run(() async {
        final placed = await _backup.choosePlace();
        if (placed == null) return null;
        return _backup.setSchedule(on: true, hour: placed.hour, minute: placed.minute);
      }, done: 'Backed up. Kaasi does it again every day.');
      return;
    }
    await _run(() => _backup.setSchedule(on: on, hour: s.hour, minute: s.minute));
  }

  Future<void> _pickTime() async {
    final s = _status ?? const BackupStatus();
    final t = await pickBackupTime(context, s);
    if (t == null) return;
    await _run(() => _backup.setSchedule(on: s.on, hour: t.hour, minute: t.minute));
  }

  Future<void> _backupNow() async {
    final s = _status ?? const BackupStatus();
    if (!s.hasPlace) return _run(_backup.choosePlace, done: 'Backed up.');
    await _run(_backup.backupNow, done: 'Backed up.');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.watch<KaasiStore>();
    final s = _status;
    final failed = s?.lastError != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, right: 4, bottom: 10),
          child: Text('Everything stays on this phone only.', style: ts(13, 500, c.muted, height: 1.35)),
        ),
        KaasiCard(
          padding: EdgeInsets.zero,
          radius: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Auto backup', style: ts(15, 700, c.text)),
                          if (s != null && backupLine(store, s).isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(backupLine(store, s), maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(12, failed ? 600 : 500, failed ? c.warn : c.muted)),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Backup time',
                      child: Material(
                        color: Colors.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: c.border, width: 1.5),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: s == null ? null : _pickTime,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(s == null ? '…' : backupTime(store, s), style: ts(15, 700, c.text)),
                                const SizedBox(width: 8),
                                AppIcon(ms('schedule'), size: 18, color: c.muted),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Switch(
                      value: s?.on ?? false,
                      onChanged: s == null || _working ? null : _toggle,
                      activeTrackColor: c.accent,
                      activeThumbColor: Colors.white,
                      inactiveTrackColor: c.track,
                      inactiveThumbColor: c.muted,
                      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                    ),
                  ],
                ),
              ),
              if (s != null && s.on && !s.exact) ...[
                Container(height: 1, color: c.border),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: PhoneBackup.allowExact,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          AppIcon(ms('alarm'), size: 18, color: c.warn),
                          const SizedBox(width: 10),
                          Expanded(child: Text('Android may back up up to an hour late.', style: ts(13, 600, c.muted, height: 1.3))),
                          const SizedBox(width: 8),
                          Text('Allow exact time', style: ts(14, 700, c.link)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              Container(height: 1, color: c.border),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: _working ? null : () => _run(_backup.choosePlace, done: 'Backed up to the new place.'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(s?.fileName ?? 'No backup file yet', style: ts(15, 700, c.text), maxLines: 1, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 2),
                              Text(s?.hasPlace == true ? (s!.folder ?? 'On this phone') : 'Pick a folder', style: ts(12, 500, c.muted)),
                            ],
                          ),
                        ),
                        Text(s?.hasPlace == true ? 'Change' : 'Choose', style: ts(14, 700, c.link)),
                      ],
                    ),
                  ),
                ),
              ),
              Container(height: 1, color: c.border),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: _working || s == null ? null : _backupNow,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Row(
                      children: [
                        if (_working)
                          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.link))
                        else
                          AppIcon(ms('save'), size: 18, color: c.link),
                        const SizedBox(width: 10),
                        Text(_working ? 'Backing up…' : 'Back up now', style: ts(15, 700, c.link)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CardButton(label: 'Restore from backup', icon: 'settings_backup_restore', onTap: () => restoreFromFile(context)),
        const SizedBox(height: 10),
        _CardButton(label: 'Export entries (CSV)', icon: 'description', onTap: () => exportEntries(context)),
        const SizedBox(height: 10),
        _DangerButton(
          label: 'Delete all data',
          outlined: true,
          onTap: () => confirmDeleteAll(context, backup: _status),
        ),
      ],
    );
  }
}

class DeleteAllButton extends StatelessWidget {
  const DeleteAllButton({super.key, this.backup});
  final BackupStatus? backup;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 200,
    child: _DangerButton(
      label: 'Delete all data',
      outlined: true,
      height: 40,
      onTap: () => confirmDeleteAll(context, backup: backup),
    ),
  );
}
