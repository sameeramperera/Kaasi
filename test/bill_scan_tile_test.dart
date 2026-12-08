import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:kasi/screens/bill_scan_tile.dart';
import 'package:kasi/services/ocr_models.dart';
import 'package:kasi/theme/kasi_theme.dart';

void main() {
  testWidgets('scanning is offered for download, then can be turned off; unsupported phones get no button', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(KasiColors.light),
        home: const Scaffold(body: BillScanTile()),
      ),
    );
    await t.runAsync(OcrModels.check);
    await t.pump();
    // No platform in tests, so the phone counts as unsupported.
    expect(OcrModels.state.value, OcrState.unsupported);
    expect((find.text('Download').evaluate().length, find.textContaining('64-bit').evaluate().length), (0, 1));

    OcrModels.state.value = OcrState.off;
    await t.pump();
    expect(find.text('Download'), findsOneWidget);
    expect(find.textContaining('31 MB'), findsOneWidget);

    OcrModels.state.value = OcrState.ready;
    await t.pump();
    expect((find.text('Turn off').evaluate().length, find.textContaining('+ menu').evaluate().length), (1, 1));
  });
}
