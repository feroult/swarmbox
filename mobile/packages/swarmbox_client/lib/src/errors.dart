import 'package:swarmbox_protocol/swarmbox_protocol.dart';

/// The box answered with an error body (04 §4.1): what the app shows or acts on, by [status] and [error.code].
final class BoxApiException implements Exception {
  const BoxApiException(this.status, this.error, {this.retryAfter});

  final int status;
  final ApiError error;

  /// How long the box asked to wait before the next try (`Retry-After`, on a 429), when it said.
  final Duration? retryAfter;

  bool get retryable => error.retryable;

  @override
  String toString() => 'BoxApiException($status ${error.code}: ${error.message})';
}

/// The box could not be reached (no connection, or something in front of it answered a 5xx without the box's body):
/// nothing reached the box.
final class BoxUnreachable implements Exception {
  const BoxUnreachable(this.cause);

  final Object cause;

  @override
  String toString() => 'BoxUnreachable($cause)';
}

/// A command went out, and no answer came in time (a send or receive timeout, a gateway that gave up waiting): the box
/// may have applied it, so it is not sent again on its own.
final class BoxNoAnswer implements Exception {
  const BoxNoAnswer(this.cause);

  final Object cause;

  @override
  String toString() => 'BoxNoAnswer($cause)';
}

/// The box answered with something the contract does not allow (a body that is not JSON, an error without its
/// body): a bug on the box side, reported as is; or something in front of the box answering instead of it (a Cloudflare
/// Access login page: [status] 401 or 403 with HTML, 03 "Transport").
final class BoxProtocolError implements Exception {
  const BoxProtocolError(this.message, [this.cause, this.status]);

  final String message;
  final Object? cause;

  /// The HTTP status of the answer, when there was one.
  final int? status;

  /// An answer that asks for a login the app cannot give by itself (Access in front of the box: its login page, or a
  /// redirect to it): not worth a retry.
  bool get isLoginWall => status == 401 || status == 403 || (status != null && status! >= 300 && status! < 400);

  @override
  String toString() => 'BoxProtocolError($message${cause == null ? '' : ': $cause'})';
}
