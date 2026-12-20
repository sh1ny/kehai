/// A minimal custom render object that paints a clipped range of rows,
/// written against nocterm's exported API only (gate G3).
library;

import 'package:nocterm/nocterm.dart';

/// Paints `lines[first]` onwards, one per row, clipped to its own size.
final class ClippedRows extends SingleChildRenderObjectComponent {
  const ClippedRows({super.key, required this.lines, required this.first});

  final List<String> lines;
  final int first;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderClippedRows(lines, first);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderClippedRows renderObject,
  ) {
    renderObject
      ..lines = lines
      ..first = first;
  }
}

/// The render object of [ClippedRows].
final class RenderClippedRows extends RenderObject {
  RenderClippedRows(this._lines, this._first);

  List<String> _lines;
  int _first;

  set lines(List<String> value) {
    _lines = value;
    markNeedsPaint();
  }

  set first(int value) {
    _first = value;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    size = constraints.constrain(
      Size(constraints.maxWidth, constraints.maxHeight),
    );
  }

  // The canvas type is not exported; the parameter type comes from the
  // overridden method.
  @override
  void paint(canvas, Offset offset) {
    super.paint(canvas, offset);
    final clipped = canvas.clip(
      Rect.fromLTWH(offset.dx, offset.dy, size.width, size.height),
    );
    for (var row = 0; row < size.height; row++) {
      final index = _first + row;
      if (index < 0 || index >= _lines.length) continue;
      clipped.drawText(Offset(0, row.toDouble()), _lines[index]);
    }
  }
}
