/// Protocol v1 of `kehai rpc`: commands and event builders (design D11,
/// ADR 0011).
library;

import 'dart:convert';

/// The protocol version named in `hello`.
const int protocolVersion = 1;

/// The longest input line in bytes, excluding its newline (1 MiB).
const int maxLineBytes = 1024 * 1024;

final RegExp _requestId = RegExp(r'^[A-Za-z0-9_.:-]{1,128}$');

/// Whether [id] is a valid request id: 1-128 characters of `A-Z a-z 0-9 _ . : -`.
bool isValidRequestId(String id) => _requestId.hasMatch(id);

/// A line that is not a valid command; [message] is the `error` text.
final class ProtocolError implements Exception {
  /// Creates an error; [to] is the request id when the line named a usable one.
  const ProtocolError(this.message, {this.to});

  /// The text of the `error` reply.
  final String message;

  /// The request id the error answers, or null.
  final String? to;

  @override
  String toString() => 'ProtocolError: $message';
}

/// A client command.
sealed class Command {
  const Command();
}

/// `submit {id, text, turn}`.
final class SubmitCommand extends Command {
  /// Creates the command.
  const SubmitCommand(this.id, this.text, this.turn);

  /// The request id.
  final String id;

  /// The prompt.
  final String text;

  /// The last journal turn the client saw.
  final int turn;
}

/// `steer {id, text, exchange, request}` (design D12).
final class SteerCommand extends Command {
  /// Creates the command.
  const SteerCommand(this.id, this.text, this.exchange, this.request);

  /// The steer's request id.
  final String id;

  /// The steer's text.
  final String text;

  /// The key of the exchange it steers.
  final String exchange;

  /// The id of the submit that started that exchange.
  final String request;
}

/// `dismiss {id, request}`: hide dropped steer [request] (design D12).
///
/// [id] only correlates the reply; it is never admitted.
final class DismissCommand extends Command {
  /// Creates the command.
  const DismissCommand(this.id, this.request);

  /// The reply's correlation id.
  final String id;

  /// The dropped steer to dismiss.
  final String request;
}

/// `interrupt`.
final class InterruptCommand extends Command {
  /// Creates the command.
  const InterruptCommand();
}

/// `answer {key, text}`.
final class AnswerCommand extends Command {
  /// Creates the command.
  const AnswerCommand(this.key, this.text, {this.prefix});

  /// The call key of the open prompt.
  final String key;

  /// The answer.
  final String text;

  /// With `allow-session` for a command grant, how many words of the argv
  /// the grant covers; null when the answer gave none.
  final int? prefix;
}

/// `status {id}`.
final class StatusCommand extends Command {
  /// Creates the command.
  const StatusCommand(this.id);

  /// The request id asked about.
  final String id;
}

/// `select`: change the model and effort of the next exchange (design D11).
final class SelectCommand extends Command {
  /// Creates the command.
  const SelectCommand({this.model, this.setEffort = false, this.effort});

  /// The model to select, or null to keep the current one.
  final String? model;

  /// Whether the command carried `effort`.
  final bool setEffort;

  /// The effort to select when [setEffort]; null is the provider default.
  final String? effort;
}

/// `result {id, handle, from, lines}`: raw lines of a stored result (design
/// D13).
final class ResultCommand extends Command {
  /// Creates the command.
  const ResultCommand(this.id, this.handle, this.from, this.lines);

  /// The read's correlation id.
  final String id;

  /// The result handle, `r/<12 hex>`.
  final String handle;

  /// The first line; a negative value counts from the end.
  final int from;

  /// How many lines to read.
  final int lines;
}

/// The command types; none of them may name a `result` read (design D13).
const Set<String> commandTypes = {
  'submit',
  'steer',
  'dismiss',
  'interrupt',
  'answer',
  'status',
  'select',
  'result',
};

/// Parses one input [line] into a command.
///
/// Throws a [ProtocolError] naming the problem for invalid JSON, a value that
/// is not an object, a missing or unknown `type`, or a malformed command.
Command parseCommand(String line) {
  final Object? decoded;
  try {
    decoded = jsonDecode(line);
  } on FormatException {
    throw const ProtocolError('invalid JSON');
  }
  if (decoded is! Map<String, Object?>) {
    throw const ProtocolError('a command must be a JSON object');
  }
  final type = decoded['type'];
  if (type is! String) {
    throw const ProtocolError('missing command type');
  }
  switch (type) {
    case 'submit':
      final id = _requestIdOf(decoded, 'submit');
      final text = decoded['text'];
      final turn = decoded['turn'];
      if (text is! String) {
        throw ProtocolError('malformed submit: text must be a string', to: id);
      }
      if (turn is! int || turn < 0) {
        throw ProtocolError(
          'malformed submit: turn must be a non-negative integer',
          to: id,
        );
      }
      return SubmitCommand(id, text, turn);
    case 'steer':
      final id = _requestIdOf(decoded, 'steer');
      final text = decoded['text'];
      final exchange = decoded['exchange'];
      final request = decoded['request'];
      if (text is! String) {
        throw ProtocolError('malformed steer: text must be a string', to: id);
      }
      if (exchange is! String || exchange.isEmpty) {
        throw ProtocolError(
          'malformed steer: exchange must be a non-empty string',
          to: id,
        );
      }
      if (request is! String || !isValidRequestId(request)) {
        throw ProtocolError(
          'malformed steer: request must be a request id',
          to: id,
        );
      }
      return SteerCommand(id, text, exchange, request);
    case 'dismiss':
      final id = _requestIdOf(decoded, 'dismiss');
      final request = decoded['request'];
      if (request is! String || !isValidRequestId(request)) {
        throw ProtocolError(
          'malformed dismiss: request must be a request id',
          to: id,
        );
      }
      return DismissCommand(id, request);
    case 'interrupt':
      return const InterruptCommand();
    case 'answer':
      final key = decoded['key'];
      final text = decoded['text'];
      if (key is! String || key.isEmpty) {
        throw const ProtocolError('malformed answer: key must be a string');
      }
      if (text is! String) {
        throw const ProtocolError('malformed answer: text must be a string');
      }
      final prefix = decoded['prefix'];
      if (prefix != null && (prefix is! int || prefix < 1)) {
        throw const ProtocolError(
          'malformed answer: prefix must be a positive integer',
        );
      }
      return AnswerCommand(key, text, prefix: prefix as int?);
    case 'status':
      return StatusCommand(_requestIdOf(decoded, 'status'));
    case 'select':
      final model = decoded['model'];
      if (model != null && (model is! String || model.isEmpty)) {
        throw const ProtocolError(
          'malformed select: model must be a non-empty string',
          to: 'select',
        );
      }
      final effort = decoded['effort'];
      if (effort != null && effort is! String) {
        throw const ProtocolError(
          'malformed select: effort must be a string or null',
          to: 'select',
        );
      }
      return SelectCommand(
        model: model as String?,
        setEffort: decoded.containsKey('effort'),
        effort: effort as String?,
      );
    case 'result':
      final id = _requestIdOf(decoded, 'result');
      final handle = decoded['handle'];
      final from = decoded['from'];
      final lines = decoded['lines'];
      if (handle is! String) {
        throw ProtocolError(
          'malformed result: handle must be a string',
          to: id,
        );
      }
      if (from is! int || lines is! int) {
        throw ProtocolError(
          'malformed result: from and lines must be integers',
          to: id,
        );
      }
      return ResultCommand(id, handle, from, lines);
    default:
      throw ProtocolError('unknown command ${_shown(type)}');
  }
}

String _requestIdOf(Map<String, Object?> command, String type) {
  final id = command['id'];
  if (id is! String || !isValidRequestId(id)) {
    throw ProtocolError(
      'malformed $type: id must be 1-128 characters of A-Z a-z 0-9 _ . : -',
    );
  }
  return id;
}

/// [text] cut to 64 characters with control characters replaced, for an error.
String _shown(String text) {
  final clean = String.fromCharCodes([
    for (final unit in text.runes) unit < 0x20 || unit == 0x7f ? 0x3f : unit,
  ]);
  return clean.length <= 64 ? clean : '${clean.substring(0, 64)}...';
}

/// `hello`: the first line, after resume finalization.
///
/// It keeps `protocol: 1`; [effort], [selection], [models], [efforts] and
/// `sensorium.maxTokens` are additive fields a v1 client may ignore.
Map<String, Object?> helloEvent({
  required String session,
  required String workspace,
  required String model,
  required int requests,
  required int calls,
  required int jobs,
  required int exchanges,
  String? effort,
  int selection = 0,
  List<String> models = const [],
  List<String> efforts = const [],
  int? sensoriumMaxTokens,
}) => {
  'type': 'hello',
  'protocol': protocolVersion,
  'session': session,
  'workspace': workspace,
  'model': model,
  'effort': effort,
  'selection': selection,
  'models': models,
  'efforts': efforts,
  'sensorium': {'maxTokens': ?sensoriumMaxTokens},
  'resumed': {
    'requests': requests,
    'calls': calls,
    'jobs': jobs,
    'exchanges': exchanges,
  },
};

/// `snapshot`: the acknowledged [tree] at journal [turn] and log [offset].
///
/// A client applies the `update` events whose offset is at least [offset].
Map<String, Object?> snapshotEvent({
  required int offset,
  required int turn,
  required Map<String, Object?> tree,
  int? selection,
}) => {
  'type': 'snapshot',
  'offset': offset,
  'turn': turn,
  'selection': ?selection,
  'tree': tree,
};

/// `update`: one committed record at its log offset.
Map<String, Object?> updateEvent(int offset, Map<String, Object?> record) => {
  'type': 'update',
  'offset': offset,
  'record': record,
};

/// `stream`: an ephemeral text or reasoning delta of the step at [turn].
Map<String, Object?> streamEvent(int turn, String kind, String delta) => {
  'type': 'stream',
  'turn': turn,
  'kind': kind,
  'delta': delta,
};

/// `reply`: the answer to the command [to].
Map<String, Object?> replyEvent(String to, [Map<String, Object?>? fields]) => {
  'type': 'reply',
  'to': to,
  'ok': true,
  ...?fields,
};

/// `error`: a refused command or a bad line, optionally for request [to].
Map<String, Object?> errorEvent(String message, {String? to}) => {
  'type': 'error',
  'to': ?to,
  'message': message,
};

/// `fatal`: the engine cannot go on and will exit 1.
Map<String, Object?> fatalEvent(String message) => {
  'type': 'fatal',
  'message': message,
};
