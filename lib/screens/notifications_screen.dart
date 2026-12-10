import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/kaasi_store.dart';
import '../services/notification_log.dart';
import '../theme/kaasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';
import '../widgets/layout.dart';

/// Opens the list: a page on the phone, a dialog on a wide screen.
void openNotifications(BuildContext context) {
  if (isDesktop(context)) {
    _dropDown(context);
  } else {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }
}

/// A panel hanging from the bell, as web apps do; a click outside closes it.
void _dropDown(BuildContext bell) {
  final box = bell.findRenderObject()! as RenderBox;
  final at = box.localToGlobal(Offset.zero);
  final screen = MediaQuery.sizeOf(bell);
  final top = at.dy + box.size.height + 8;
  final right = (screen.width - at.dx - box.size.width).clamp(12.0, screen.width);
  showGeneralDialog<void>(
    context: bell,
    barrierDismissible: true,
    barrierLabel: 'Close notifications',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, _) {
      final c = ctx.c;
      return Stack(
        children: [
          Positioned(
            top: top,
            right: right,
            child: Material(
              color: c.surface,
              elevation: 12,
              shadowColor: Colors.black38,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 400, minWidth: 400, maxHeight: (screen.height - top - 24).clamp(200.0, 640.0)),
                child: const SingleChildScrollView(padding: EdgeInsets.all(16), child: NotificationsPanel(compact: true)),
              ),
            ),
          ),
        ],
      );
    },
    transitionBuilder: (ctx, anim, _, child) => FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -0.02), end: Offset.zero).animate(anim),
        child: child,
      ),
    ),
  );
}

/// A bell with the unread count.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: NotificationLog.unread,
      builder: (context, unread, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          RoundIconButton(icon: ms('notifications'), label: unread > 0 ? 'Notifications, $unread new' : 'Notifications', size: size, onTap: () => openNotifications(context)),
          if (unread > 0)
            Positioned(
              top: -2,
              right: -2,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  height: 18,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(color: const Color(0xFFFF6B4A), borderRadius: BorderRadius.circular(9)),
                  child: Text(
                    unread > 9 ? '9+' : '$unread',
                    textAlign: TextAlign.center,
                    style: ts(11, 800, const Color(0xFF1A0A05), height: 18 / 11),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          NotificationsPanel(
            leading: RoundIconButton(icon: ms('chevron_left'), label: 'Back', onTap: () => Navigator.of(context).pop()),
          ),
        ],
      ),
    ),
  );
}

/// The list with its heading; marks everything seen when opened.
class NotificationsPanel extends StatefulWidget {
  const NotificationsPanel({super.key, this.leading, this.compact = false});
  final Widget? leading;

  /// The drop-down from the bell: a smaller title.
  final bool compact;

  @override
  State<NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<NotificationsPanel> {
  NotificationList? _list;
  late final NotificationLog _log;

  @override
  void initState() {
    super.initState();
    final store = context.read<KaasiStore>();
    _log = NotificationLog.of(store);
    // New ones keep their dot while the list is open.
    NotificationLog.refresh(store).then((list) {
      if (mounted) setState(() => _list = list);
      NotificationLog.unread.value = 0;
      if (list.unread > 0) _log.markSeen().catchError((Object _) {});
    });
  }

  /// A swipe either way clears that one.
  void _remove(AppNotification n) {
    final l = _list;
    if (l == null) return;
    setState(
      () => _list = NotificationList([
        for (final x in l.items)
          if (!identical(x, n)) x,
      ], l.seenAt),
    );
    _log.remove(n.at).catchError((Object _) {});
  }

  Future<void> _clear() async {
    final before = _list;
    setState(() => _list = NotificationList(const [], DateTime.now()));
    NotificationLog.unread.value = 0;
    try {
      await _log.clear();
    } catch (_) {
      if (!mounted) return;
      setState(() => _list = before);
      NotificationLog.unread.value = before?.unread ?? 0;
      showToast(context, "Couldn't clear the notifications. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final list = _list;
    final items = list?.items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (widget.leading != null) ...[widget.leading!, const SizedBox(width: 12)],
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('Notifications', maxLines: 1, style: ts(widget.compact ? 18 : 26, 800, c.text, spacing: widget.compact ? -0.2 : -0.6)),
              ),
            ),
          ],
        ),
        if (items != null && items.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: Text('Swipe one away to clear it', maxLines: 2, style: ts(13, 600, c.muted))),
              const SizedBox(width: 8),
              _HeadButton(icon: 'delete', label: 'Clear all', onTap: _clear),
            ],
          ),
        ],
        const SizedBox(height: 18),
        if (items == null)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Center(
              child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3, color: c.link)),
            ),
          )
        else if (items.isEmpty)
          const _Empty()
        else
          KaasiCard(
            padding: EdgeInsets.zero,
            radius: 24,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: c.border),
                    Dismissible(
                      key: ValueKey('${items[i].at.millisecondsSinceEpoch}|${items[i].title}'),
                      dismissThresholds: const {DismissDirection.startToEnd: 0.25, DismissDirection.endToStart: 0.25},
                      background: const _ClearMark(left: true),
                      secondaryBackground: const _ClearMark(left: false),
                      onDismissed: (_) => _remove(items[i]),
                      child: _Row(items[i], unread: list!.isUnread(items[i])),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _HeadButton extends StatelessWidget {
  const _HeadButton({required this.icon, required this.label, required this.onTap});
  final String icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface,
      shape: StadiumBorder(side: BorderSide(color: c.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(ms(icon), size: 16, color: c.link),
              const SizedBox(width: 5),
              Text(label, style: ts(13, 700, c.text)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClearMark extends StatelessWidget {
  const _ClearMark({required this.left});
  final bool left;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      color: c.warn.withValues(alpha: 0.14),
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AppIcon(ms('delete'), size: 20, color: c.warn),
          const SizedBox(width: 6),
          Text('Clear', style: ts(14, 700, c.warn)),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.n, {required this.unread});
  final AppNotification n;
  final bool unread;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final store = context.read<KaasiStore>();
    final (icon, swatch) = switch (n.kind) {
      NoticeKind.nudge => ('edit_note', c.swatch(Hue.orange)),
      NoticeKind.balance => ('account_balance', c.swatch(Hue.blue)),
      NoticeKind.loans => ('handshake', c.swatch(Hue.purple)),
      NoticeKind.review => ('inbox', c.swatch(Hue.cyan)),
      NoticeKind.subscription => ('autorenew', c.swatch(Hue.pink)),
      NoticeKind.backup => ('task_alt', c.swatch(Hue.green)),
      NoticeKind.backupFailed => ('error', Swatch(c.warn, c.warn.withValues(alpha: 0.14))),
    };
    return Container(
      color: unread ? c.accentTint.withValues(alpha: 0.45) : c.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: ms(icon), swatch: swatch, size: 42, circle: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (unread) ...[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: c.link, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(child: Text(n.title, style: ts(15, unread ? 800 : 600, c.text))),
                    const SizedBox(width: 8),
                    Text(_when(n.at, store), style: ts(12, 500, c.muted)),
                  ],
                ),
                if (n.text.isNotEmpty) ...[const SizedBox(height: 3), Text(n.text, style: ts(13, 500, c.muted, height: 1.35))],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _when(DateTime at, KaasiStore store) {
    final now = DateTime.now();
    final days = DateTime(now.year, now.month, now.day).difference(DateTime(at.year, at.month, at.day)).inDays;
    final day = switch (days) {
      0 => 'Today',
      1 => 'Yesterday',
      _ => DateFormat(at.year == now.year ? 'd MMM' : 'd MMM y').format(at),
    };
    return '$day, ${store.time(at)}';
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          IconTile(icon: ms('notifications_off'), swatch: Swatch(c.muted, c.surface2), size: 56, iconSize: 26, circle: true),
          const SizedBox(height: 14),
          Text('No notifications', style: ts(16, 700, c.text)),
          const SizedBox(height: 4),
          Text('Reminders and backups will show here.', textAlign: TextAlign.center, style: ts(13, 500, c.muted)),
        ],
      ),
    );
  }
}
