import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:kaasi/app.dart';

void main() {
  testWidgets('the browser root makes text selectable and follows page changes', (t) async {
    Widget app(String text) => MaterialApp(
      builder: (_, child) => SelectableRoot(child: child!),
      home: Scaffold(body: Text(text)),
    );
    await t.pumpWidget(app('Rs 1,250'));
    expect(find.byType(SelectionArea), findsOneWidget);
    expect(find.text('Rs 1,250'), findsOneWidget);
    await t.pumpWidget(app('Rs 2,000'));
    expect(find.text('Rs 2,000'), findsOneWidget);
  });
}
