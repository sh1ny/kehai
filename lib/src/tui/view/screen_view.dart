/// Paints a [ScreenFrame]: every row as its safe runs, markers in reverse
/// video and nothing else in reverse video (design D21).
library;

import 'package:nocterm/nocterm.dart';

import '../safe_text.dart';
import 'dock_layout.dart';

/// The style of a marker.
const markerStyle = TextStyle(reverse: true);

/// Draws the frame [frame] holds and redraws when it changes.
final class ScreenView extends StatelessComponent {
  const ScreenView(this.frame, {super.key});

  final ValueListenable<ScreenFrame> frame;

  @override
  Component build(BuildContext context) => ValueListenableBuilder<ScreenFrame>(
    valueListenable: frame,
    builder: (context, frame, _) => FrameRows(frame),
  );
}

/// The rows of one frame, painted top to bottom.
final class FrameRows extends SingleChildRenderObjectComponent {
  const FrameRows(this.frame, {super.key});

  final ScreenFrame frame;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderFrameRows(frame);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderFrameRows renderObject,
  ) {
    renderObject.frame = frame;
  }
}

/// The render object of [FrameRows].
final class RenderFrameRows extends RenderObject {
  RenderFrameRows(this._frame);

  ScreenFrame _frame;

  set frame(ScreenFrame value) {
    if (identical(value, _frame)) return;
    _frame = value;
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
    final rows = _frame.rows;
    // The status line stays on the last row whatever the frame's length.
    final height = size.height.toInt();
    final first = rows.length > height ? rows.length - height : 0;
    for (var i = first; i < rows.length; i++) {
      final y = offset.dy + i - first;
      var x = offset.dx;
      for (final run in rows[i].runs) {
        if (run.text.isEmpty) continue;
        canvas.drawText(
          Offset(x, y),
          run.text,
          style: run.marker ? markerStyle : null,
        );
        x += runColumns([run]);
      }
    }
  }
}
