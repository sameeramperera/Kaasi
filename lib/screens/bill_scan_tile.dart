import 'package:material_ui/material_ui.dart';

import '../services/ocr_models.dart';
import '../theme/kasi_theme.dart';
import '../widgets/app_icon.dart';
import '../widgets/common.dart';

/// Turns bill scanning on by downloading the text reader; only then does + offer Scan a bill.
class BillScanTile extends StatefulWidget {
  const BillScanTile({super.key});

  @override
  State<BillScanTile> createState() => _BillScanTileState();
}

class _BillScanTileState extends State<BillScanTile> {
  @override
  void initState() {
    super.initState();
    OcrModels.check();
  }

  String get _size => '${(OcrModels.totalBytes / 1000000).round()} MB';

  Future<void> _download() async {
    final yes = await confirmAction(
      context,
      title: 'Download the bill reader?',
      message:
          'Kasi downloads PaddleOCR\'s text reader ($_size) from Hugging Face, where PaddlePaddle publishes it. Only the files are fetched: your bills and money never leave the phone. Use Wi-Fi if you can.',
      action: 'Download',
    );
    if (!yes || !mounted) return;
    try {
      await OcrModels.download();
      if (mounted) showToast(context, 'Bill scanning is on. Find Scan a bill under +.');
    } catch (_) {
      if (mounted) showToast(context, "The download didn't finish. Check your connection and try again.");
    }
  }

  Future<void> _remove() async {
    final yes = await confirmAction(
      context,
      title: 'Turn off bill scanning?',
      message: 'The text reader is deleted to free $_size. You can download it again any time.',
      action: 'Turn off',
    );
    if (!yes) return;
    await OcrModels.remove();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ValueListenableBuilder<OcrState>(
      valueListenable: OcrModels.state,
      builder: (context, st, _) {
        final (sub, hue) = switch (st) {
          OcrState.checking => ('Checking…', Hue.gray),
          OcrState.unsupported => ('Needs a 64-bit phone with Android 8 or later', Hue.gray),
          OcrState.off => ('Download the reader ($_size) to scan bills from +', Hue.blue),
          OcrState.downloading => ('Downloading the reader…', Hue.blue),
          OcrState.ready => ('On. Scan a bill is in the + menu', Hue.green),
        };
        return KasiCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          radius: 24,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconTile(icon: ms('photo_camera'), swatch: c.swatch(hue), size: 40, iconSize: 20, circle: true),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Scan bills', style: ts(15, 700, c.text)),
                        const SizedBox(height: 2),
                        Text(sub, style: ts(12, 500, st == OcrState.ready ? c.pos : c.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  switch (st) {
                    OcrState.off => _Button(label: 'Download', onTap: _download, primary: true),
                    OcrState.downloading => _Button(label: 'Cancel', onTap: OcrModels.cancel),
                    OcrState.ready => _Button(label: 'Turn off', onTap: _remove),
                    _ => const SizedBox.shrink(),
                  },
                ],
              ),
              if (st == OcrState.downloading)
                ValueListenableBuilder<double>(
                  valueListenable: OcrModels.progress,
                  builder: (context, p, _) => Padding(
                    padding: const EdgeInsets.only(top: 12, left: 54),
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(value: p, minHeight: 6, color: c.link, backgroundColor: c.track),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text('${(p * 100).round()}%', style: ts(12, 700, c.muted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Button extends StatelessWidget {
  const _Button({required this.label, required this.onTap, this.primary = false});
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: primary ? c.accent : c.surface2,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(label, style: ts(13, 700, primary ? Colors.white : c.text)),
        ),
      ),
    );
  }
}
