/// Where the PDF → Word backend (./converter-api) lives.
///
/// Empty = same site. On https://publishare.web.app, Firebase Hosting
/// forwards /api/** to the Cloud Run service (see firebase.json), so the
/// app just calls /api/pdf-to-word on its own domain.
///
/// To use a backend somewhere else, change the default below, or pass it
/// when building/running without editing code:
///   flutter run -d chrome --web-port 5000 \
///     --dart-define=CONVERTER_API=http://localhost:8000
const String kConverterApiBase = String.fromEnvironment(
  'CONVERTER_API',
  defaultValue: '',
);

/// Largest PDF the backend accepts (its MAX_UPLOAD_MB). Checked before
/// uploading so people don't wait for an upload that will be rejected.
const int kConverterMaxUploadMb = 25;
