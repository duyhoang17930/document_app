sealed class CoreFailure implements Exception {
  const CoreFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class CanceledFailure extends CoreFailure {
  const CanceledFailure() : super('The operation was canceled.');
}

final class PermissionFailure extends CoreFailure {
  const PermissionFailure() : super('The required permission was not granted.');
}

final class UnsupportedFileFailure extends CoreFailure {
  const UnsupportedFileFailure(String extension)
    : super('Unsupported file type: $extension');
}

final class CorruptFileFailure extends CoreFailure {
  const CorruptFileFailure() : super('The file is corrupt or invalid.');
}

final class NotFoundFailure extends CoreFailure {
  const NotFoundFailure(String subject) : super('Not found: $subject');
}

final class PasswordRequiredFailure extends CoreFailure {
  const PasswordRequiredFailure()
    : super('A password is required to open this document.');
}

final class FileTooLargeFailure extends CoreFailure {
  const FileTooLargeFailure(int sizeBytes)
    : super('The file is too large to process: $sizeBytes bytes.');
}

final class StorageFullFailure extends CoreFailure {
  const StorageFullFailure() : super('There is not enough storage space.');
}

final class NetworkConsentRequiredFailure extends CoreFailure {
  const NetworkConsentRequiredFailure()
    : super('Network processing requires explicit consent.');
}

final class NetworkFailure extends CoreFailure {
  const NetworkFailure(super.message);
}

final class ConversionFailure extends CoreFailure {
  const ConversionFailure(super.message);
}

final class ConflictFailure extends CoreFailure {
  const ConflictFailure() : super('The document changed outside the app.');
}
