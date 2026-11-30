import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// The box answered with an error body (04 §4.1): what the app shows or acts on, by [status] and [error.code].
final class BoxApiException implements Exception {
  const BoxApiException(this.status, this.error);

  final int status;
  final ApiError error;

  bool get retryable => error.retryable;

  @override
  String toString() => 'BoxApiException($status ${error.code}: ${error.message})';
}

/// The box could not be reached, or did not answer in time.
final class BoxUnreachable implements Exception {
  const BoxUnreachable(this.cause);

  final Object cause;

  @override
  String toString() => 'BoxUnreachable($cause)';
}

/// The box answered with something the contract does not allow (a body that is not JSON, an error without its
/// body): a bug on the box side, reported as is.
final class BoxProtocolError implements Exception {
  const BoxProtocolError(this.message, [this.cause]);

  final String message;
  final Object? cause;

  @override
  String toString() => 'BoxProtocolError($message${cause == null ? '' : ': $cause'})';
}
