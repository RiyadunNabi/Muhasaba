/// App-wide failure type. Repositories convert low-level exceptions
/// (network, PostgREST, auth) into one of these, so presentation code only
/// ever deals with [Failure]s and can show a friendly message.
sealed class Failure implements Exception {
  const Failure(this.message, {this.cause});

  /// Human-readable message, safe to show in the UI.
  final String message;

  /// The original error, kept for logging/debugging.
  final Object? cause;

  @override
  String toString() => '$runtimeType: $message';
}

/// No internet / host unreachable / timeout.
final class NetworkFailure extends Failure {
  const NetworkFailure([
    super.message = 'No internet connection. Check your network and retry.',
  ]) : super();

  const NetworkFailure.withCause(Object cause)
    : super(
        'No internet connection. Check your network and retry.',
        cause: cause,
      );
}

/// Session missing/expired or sign-in failed.
final class AuthFailure extends Failure {
  const AuthFailure(super.message, {super.cause});
}

/// Input rejected by business rules (raised by use cases or DB constraints).
final class ValidationFailure extends Failure {
  const ValidationFailure(super.message, {super.cause});
}

/// The row is still referenced elsewhere (e.g. deleting a tag used by cards).
final class ConflictFailure extends Failure {
  const ConflictFailure(super.message, {super.cause});
}

/// The backend returned an unexpected error.
final class ServerFailure extends Failure {
  const ServerFailure(super.message, {super.cause});
}

/// Anything we did not anticipate.
final class UnknownFailure extends Failure {
  const UnknownFailure([
    super.message = 'Something went wrong. Please try again.',
  ]) : super();

  const UnknownFailure.withCause(Object cause)
    : super('Something went wrong. Please try again.', cause: cause);
}
