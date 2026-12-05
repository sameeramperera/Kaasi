/// Phone and browser builds share these names; the build picks one file, so the browser never includes SQLite, ML
/// Kit or the server.
library;

export 'platform_phone.dart' if (dart.library.js_interop) 'platform_browser.dart';
