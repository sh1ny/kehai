import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:kehai/kehai.dart';
import 'package:test/test.dart';

import '../support/grant_support.dart';

bool _running(List<int> bytes) =>
    utf8.decode(bytes, allowMalformed: true).contains('"status":"running"');

void main() {
  test('Append fails', () async {
    final h = await GrantHarness.create();
    h.io.onWrite = (bytes) async {
      if (_running(bytes)) throw const FileSystemException('disk full');
    };
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await expectLater(done, throwsA(isA<StorageError>()));

    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
    expect(h.starts, isEmpty);
  });

  test('Cancel before the queue head', () async {
    late GrantHarness h;
    final held = Completer<void>();
    final flushing = Completer<void>();
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async {
          // Another record takes the queue head and its flush is held.
          h.io.beforeFlush = () async {
            h.io.beforeFlush = null;
            flushing.complete();
            await held.future;
          };
          unawaited(h.nextTurn());
          await flushing.future;
        },
      ),
    );
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await flushing.future;
    await pumpEventQueue();
    unawaited(h.runtime.cancelTurn());
    held.complete();
    await done;

    expect(h.node('b1')['status'], 'cancelled');
    expect(h.permission('b1'), {
      'decision': 'allow',
      'by': 'answer',
      'scope': 'none',
      'reason': grantCancelledReason,
    });
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
    expect(h.starts, isEmpty);
  });

  test('Cancel during a held flush', () async {
    late GrantHarness h;
    final held = Completer<void>();
    final flushing = Completer<void>();
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async {
          // The next flush is the granting `running` record's.
          h.io.beforeFlush = () async {
            h.io.beforeFlush = null;
            flushing.complete();
            await held.future;
          };
        },
      ),
    );
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await flushing.future;
    unawaited(h.runtime.cancelTurn());
    held.complete();
    await done;

    expect(h.node('b1')['status'], 'cancelled');
    expect(h.permission('b1')['scope'], 'session');
    expect(h.grants.installed, hasLength(1));
    expect(h.grants.reserved, 0);
    expect(h.starts, isEmpty);
  });

  test('Granting record survives a failed flush', () async {
    late GrantHarness h;
    h = await GrantHarness.create(
      seams: ToolRuntimeSeams(
        beforeRunning: (key) async {
          h.io.beforeFlush = () async {
            h.io.beforeFlush = null;
            throw const FileSystemException('flush failed');
          };
        },
      ),
    );
    final done = h.bash('b1', 'dart test a.dart');
    final item = await h.nextPrompt();
    expect(h.answer(item, 'allow-session', prefix: 2), isNull);
    await expectLater(done, throwsA(isA<StorageError>()));
    expect(h.grants.installed, isEmpty);
    expect(h.grants.reserved, 0);
    expect(h.starts, isEmpty);

    final again = await GrantHarness.create(reopen: h);
    expect(again.permission('b1')['scope'], 'session');
    final next = again.bash('b2', 'dart test b.dart');
    final prompt = await again.nextPrompt();
    expect(prompt.input['command'], 'dart test b.dart');
    again.answer(prompt, 'deny');
    await next;
  });
}
