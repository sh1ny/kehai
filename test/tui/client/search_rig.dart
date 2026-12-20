// Helpers for the search tests: a list of blocks that changes like the
// mirror's, and frames that check the per-frame limits.
library;

import 'dart:convert';

import 'package:kehai/src/tui/model/search.dart';
import 'package:kehai/src/tui/model/transcript.dart';
import 'package:test/test.dart';

/// A step's text block.
Block textBlock(String key, String text) => Block(
  key: 'body/steps/$key',
  kind: BlockKind.text,
  title: '',
  text: text,
  active: false,
);

/// [n] matches of `retry`, each followed by a space.
String retries(int n) => 'retry ' * n;

/// The blocks a search reads; every change makes a new list, as a rebuilt
/// transcript does.
final class BlockList {
  BlockList(List<Block> blocks) : _blocks = List.unmodifiable(blocks);

  List<Block> _blocks;

  List<Block> call() => _blocks;

  void set(String key, String text) => _blocks = List.unmodifiable([
    for (final b in _blocks)
      b.key == 'body/steps/$key' ? textBlock(key, text) : b,
  ]);

  void remove(String key) => _blocks = List.unmodifiable([
    for (final b in _blocks)
      if (b.key != 'body/steps/$key') b,
  ]);

  void add(Block block) => _blocks = List.unmodifiable([..._blocks, block]);
}

/// The UTF-8 length of [text].
int bytesOf(String text) => utf8.encode(text).length;

/// One frame: checks the frame stayed within its limits.
void frame(TranscriptSearch search) {
  search.step();
  expect(search.bytesScanned, lessThanOrEqualTo(searchSliceBytes));
  expect(search.blocksVisited, lessThanOrEqualTo(searchBlockLimit));
  expect(search.count, lessThanOrEqualTo(searchCap));
}

/// Frames until the scan has no work left; returns how many ran.
int finish(TranscriptSearch search, {int limit = 400, void Function()? each}) {
  var frames = 0;
  while (search.working) {
    if (++frames > limit) fail('the scan did not finish in $limit frames');
    frame(search);
    each?.call();
  }
  return frames;
}

/// The offsets of every occurrence of [query] in [text], overlapping ones
/// included.
List<int> occurrences(String text, String query) {
  final found = <int>[];
  for (var p = text.indexOf(query); p >= 0; p = text.indexOf(query, p + 1)) {
    found.add(p);
  }
  return found;
}
