// Picks the web implementation when running in a browser, and a harmless
// stub everywhere else (desktop/mobile), so the app still compiles there.
export 'blob_frame_stub.dart'
    if (dart.library.js_interop) 'blob_frame_web.dart';
