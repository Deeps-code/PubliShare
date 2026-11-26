/// Shared types for the converters.
library;

/// Thrown when a file can't be converted, with a message for the user.
class ConversionException implements Exception {
  final String message;
  const ConversionException(this.message);
  @override
  String toString() => message;
}

/// Where a server conversion (PDF → Word) is up to.
enum ConversionStage { uploading, converting, downloading }

/// [fraction] is 0–1 while uploading/downloading, null when unknown.
typedef ConversionProgress =
    void Function(ConversionStage stage, double? fraction);
