/// Domain and data layer exceptions.
sealed class AppException implements Exception {
  const AppException(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

class ValidationException extends AppException {
  const ValidationException(super.message, [super.cause]);
}

class DuplicateEntryException extends AppException {
  const DuplicateEntryException(super.message, [super.cause]);
}

class NotFoundException extends AppException {
  const NotFoundException(super.message, [super.cause]);
}

class DatabaseFailure extends AppException {
  const DatabaseFailure(super.message, [super.cause]);
}

class BackupException extends AppException {
  const BackupException(super.message, [super.cause]);
}
