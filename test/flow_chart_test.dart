import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaasi/data/kaasi_store.dart';
import 'package:kaasi/screens/web/web_kit.dart';
import 'package:kaasi/theme/kaasi_theme.dart';

void main() {
  testWidgets('bars stand on the zero line even when only one month has money', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: KaasiStore(),
        child: MaterialApp(
          theme: buildTheme(KaasiColors.light),
          home: const Scaffold(
            body: SizedBox(width: 700, child: FlowChart(months: [('Nov', 0, 0), ('Dec', 200000, 110000)])),
          ),
        ),
      ),
    );
    double bottom(String tip) => t.getBottomLeft(find.byWidgetPredicate((w) => w is Tooltip && w.message == tip)).dy;
    final zero = bottom('Income Rs 0.00');
    expect(bottom('Income Rs 200,000.00'), moreOrLessEquals(zero));
    expect(bottom('Spent Rs 110,000.00'), moreOrLessEquals(zero));
    final top = t.getTopLeft(find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Income Rs 200,000.00')).dy;
    expect(zero - top, greaterThan(150));
  });
}
