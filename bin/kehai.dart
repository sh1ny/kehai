import 'package:kehai/src/cli/cli.dart';

/// Runs the command line, flushes the standard streams that did not fail and
/// exits with its code.
Future<void> main(List<String> args) => runExecutable(args);
