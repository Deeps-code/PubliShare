// Uploads a PDF to the converter backend and returns the .docx.
// The browser version uses XMLHttpRequest (for upload progress); other
// platforms get a stub, since the backend is reached through the website.
export 'converter_api_stub.dart'
    if (dart.library.js_interop) 'converter_api_web.dart';
