/// Request correlation types for `meta/requests`.
library;

/// The result of admitting a request id with a fingerprint.
///
/// Only a newly admitted request may be executed. A known request returns the
/// recorded node, which holds its `state` and any `outcome` or `reason`, and
/// gives no permission to execute.
final class Admission {
  /// The request was recorded by this call: as `admitted`, or as `failed`
  /// with [dropped] when the admission's own decision dropped it.
  const Admission.newlyAdmitted({this.dropped}) : node = null;

  /// The request was already recorded; [node] is a copy of its record.
  const Admission.existing(Map<String, Object?> this.node) : dropped = null;

  /// The reason a new record was written `failed` instead of `admitted`.
  final String? dropped;

  /// The recorded node of an existing request, or `null` when newly admitted.
  final Map<String, Object?>? node;

  /// Whether this call recorded the request. Only one recorded `admitted`
  /// may be executed.
  bool get isNew => node == null;

  /// The recorded state: of an existing request, or of the new record.
  String get state => node != null
      ? node!['state']! as String
      : dropped == null
      ? 'admitted'
      : 'failed';
}

/// A request id that is already recorded under a different fingerprint.
final class RequestCollision implements Exception {
  /// Creates the error for the colliding request [id].
  const RequestCollision(this.id);

  /// The stable error category.
  String get reason => 'request id collision';

  /// The colliding request id.
  final String id;

  /// A readable message naming the reason and the id.
  String get message =>
      '$reason: request "$id" is recorded with a different fingerprint';

  @override
  String toString() => 'RequestCollision: $message';
}

/// A new request refused by the caller's check in the admission's own
/// decision; nothing was appended.
final class AdmissionRefused implements Exception {
  /// Creates the refusal with [reason].
  const AdmissionRefused(this.reason);

  /// Why the request was not admitted.
  final String reason;

  @override
  String toString() => 'AdmissionRefused: $reason';
}

/// How a steered step's attachment ended at the writer's queue head.
enum AttachOutcome {
  /// The step record and every listed steer's completion were appended.
  attached,

  /// The cancel token had fired: no step, the exchange's steers dropped.
  cancelled,

  /// The exchange was no longer running: no step, its steers dropped.
  stale,
}

/// The text a steer is dropped with: `dropped: <why>`.
String droppedReason(String why) => 'dropped: $why';
