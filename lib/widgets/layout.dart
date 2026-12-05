import 'package:material_ui/material_ui.dart';

import '../platform/platform.dart' show isBrowser;

/// Window width from which the browser uses the desktop layout.
const desktopMinWidth = 900.0;

bool isDesktop(BuildContext context) => isBrowser && MediaQuery.sizeOf(context).width >= desktopMinWidth;
