import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'platform/platform.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final ofl = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['Inter'], ofl);
    final icons = await rootBundle.loadString('assets/icons/LICENSE.txt');
    yield LicenseEntryWithLineBreaks(['Material Symbols'], icons);
    final flags = await rootBundle.loadString('assets/flags/LICENSE.txt');
    yield LicenseEntryWithLineBreaks(['circle-flags'], flags);
  });
  runApp(await startApp());
}

/// QuickAddActivity's entry point.
@pragma('vm:entry-point')
Future<void> quickAddMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await startQuickAdd());
}
