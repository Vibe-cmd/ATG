/// Why an operation failed, in terms the UI can explain calmly.
enum FailureKind {
  invalidCredentials,
  emailTaken,
  weakPassword,
  emailConfirmationRequired,
  network,
  notFound,
  permission,

  /// The thing already exists (for example a duplicate registration number).
  conflict,

  /// The server refused the input; the message says why.
  invalid,
  unknown,
}

class Failure {
  const Failure(this.kind, this.message);

  final FailureKind kind;

  /// A plain-language message that is safe to show to the user. Never a raw
  /// exception or stack trace.
  final String message;

  @override
  String toString() => 'Failure($kind, $message)';
}

/// Repositories return a [Result] instead of throwing, so screens must handle
/// the failure case.
sealed class Result<T> {
  const Result();

  R when<R>({
    required R Function(T value) ok,
    required R Function(Failure failure) err,
  }) => switch (this) {
    Ok<T>(:final value) => ok(value),
    Err<T>(:final failure) => err(failure),
  };

  T? get valueOrNull => switch (this) {
    Ok<T>(:final value) => value,
    Err<T>() => null,
  };

  Failure? get failureOrNull => switch (this) {
    Ok<T>() => null,
    Err<T>(:final failure) => failure,
  };
}

class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

class Err<T> extends Result<T> {
  const Err(this.failure);
  final Failure failure;
}
