/// The client's key map: which named action each input event reaches in
/// each input layer.
///
/// The router only names the action. What the action then does depends on
/// the client's state (a running turn, an empty draft, an armed prompt) and
/// belongs to the client model. Ctrl+G is deliberately unbound.
library;

import '../input/events.dart';

/// The layer that owns input.
enum InputLayer {
  /// The ordinary composer.
  composer,

  /// An open permission prompt or question in the dock.
  prompt,

  /// An overlay: `/sense`, help, search, a picker or the prompt detail.
  overlay,

  /// A window below the minimum size: only Ctrl+C and resizes act.
  tooSmall,
}

/// The named actions of the key map.
enum KeyAction {
  /// Enter: submit when idle, queue while a turn runs.
  submit,

  /// Shift+Enter, Ctrl+J or Alt+Enter: insert a newline.
  newline,

  /// Alt+M: steer now while a turn runs, submit when idle.
  steer,

  /// Alt+Up: pull the last queued message back into the draft.
  pullQueued,

  /// Ctrl+O: the prompt's detail with a prompt open, else fold or unfold.
  detailOrFold,

  /// Alt+/: search the transcript.
  search,

  /// Ctrl+C: the first of close, clear, interrupt or the exit hint.
  cancel,

  /// Alt+E: expand the paste chip before the cursor.
  expandChip,

  /// Alt+U: the undelivered steers list.
  undeliveredSteers,

  /// Ctrl+D: quit on an empty draft.
  quit,

  /// Alt+L: redraw the screen.
  redraw,

  /// Esc: close the innermost layer.
  escape,

  /// PgUp.
  pageUp,

  /// PgDn.
  pageDown,

  /// Ctrl+Up.
  lineUp,

  /// Ctrl+Down.
  lineDown,

  /// Ctrl+Home.
  scrollTop,

  /// Ctrl+End: scroll to the end and follow the tail.
  scrollEnd,

  /// Mouse wheel up.
  wheelUp,

  /// Mouse wheel down.
  wheelDown,

  /// Up: the earlier prompt on an empty draft, else the cursor.
  historyUp,

  /// Down: the later prompt during recall, else the cursor.
  historyDown,

  /// Left.
  cursorLeft,

  /// Right.
  cursorRight,

  /// Home.
  lineStart,

  /// End.
  lineEnd,

  /// Ctrl+Left or Alt+Left: to the start of the word before the cursor.
  wordLeft,

  /// Ctrl+Right or Alt+Right: to the end of the word after the cursor.
  wordRight,

  /// Ctrl+W or Alt+Backspace: delete back to the start of the word.
  deleteWordBackward,

  /// Backspace.
  deleteBackward,

  /// Delete.
  deleteForward,

  /// Typed text.
  insertText,

  /// A bracketed paste.
  paste,

  /// Enter on a prompt or a picker: choose the selection.
  choose,

  /// A digit on a prompt: choose that choice.
  chooseNumber,

  /// Up or Left on a prompt or a picker.
  selectPrevious,

  /// Down or Right on a prompt or a picker.
  selectNext,

  /// A resize.
  resize,

  /// A paste too large to accept.
  pasteTooLarge,
}

/// The action an event reached, with its text or number when it has one.
final class RoutedAction {
  const RoutedAction(this.action, {this.text, this.number});

  final KeyAction action;
  final String? text;
  final int? number;

  @override
  bool operator ==(Object other) =>
      other is RoutedAction &&
      other.action == action &&
      other.text == text &&
      other.number == number;

  @override
  int get hashCode => Object.hash(action, text, number);

  @override
  String toString() => [
    action.name,
    if (text != null) 'text=${text!.length}',
    if (number != null) 'number=$number',
  ].join(' ');
}

/// The action [event] reaches in [layer], or null when it is unbound there.
RoutedAction? route(InputEvent event, InputLayer layer) {
  switch (event) {
    case ResizeEvent():
      return const RoutedAction(KeyAction.resize);
    case PasteTooLargeEvent():
      return layer == InputLayer.composer
          ? const RoutedAction(KeyAction.pasteTooLarge)
          : null;
    case PasteEvent(:final text):
      return switch (layer) {
        InputLayer.composer => RoutedAction(KeyAction.paste, text: text),
        InputLayer.overlay => RoutedAction(KeyAction.insertText, text: text),
        _ => null,
      };
    case FocusEvent():
      return null;
    case MouseEvent(:final action):
      if (layer == InputLayer.tooSmall) return null;
      return switch (action) {
        MouseAction.wheelUp => const RoutedAction(KeyAction.wheelUp),
        MouseAction.wheelDown => const RoutedAction(KeyAction.wheelDown),
        _ => null,
      };
    case KeyEvent():
      return _key(event, layer);
  }
}

RoutedAction? _key(KeyEvent e, InputLayer layer) {
  // Ctrl+C acts in every layer and never answers a prompt.
  if (e.key == Key.char && e.ctrl && !e.alt && e.char == 'c') {
    return const RoutedAction(KeyAction.cancel);
  }
  if (layer == InputLayer.tooSmall) return null;

  final global = _global(e);
  if (global != null) return global;

  return switch (layer) {
    InputLayer.composer => _composer(e),
    InputLayer.prompt => _prompt(e),
    InputLayer.overlay => _overlay(e),
    InputLayer.tooSmall => null,
  };
}

/// Chords that mean the same in every layer.
RoutedAction? _global(KeyEvent e) {
  final plain = !e.ctrl && !e.alt && !e.shift;
  if (e.key == Key.escape && plain) return const RoutedAction(KeyAction.escape);
  if (e.key == Key.pageUp && plain) return const RoutedAction(KeyAction.pageUp);
  if (e.key == Key.pageDown && plain) {
    return const RoutedAction(KeyAction.pageDown);
  }
  if (e.ctrl && !e.alt) {
    switch (e.key) {
      case Key.up:
        return const RoutedAction(KeyAction.lineUp);
      case Key.down:
        return const RoutedAction(KeyAction.lineDown);
      case Key.home:
        return const RoutedAction(KeyAction.scrollTop);
      case Key.end:
        return const RoutedAction(KeyAction.scrollEnd);
      case Key.char when e.char == 'o':
        return const RoutedAction(KeyAction.detailOrFold);
      default:
        break;
    }
  }
  if (e.alt && !e.ctrl && e.key == Key.char && e.char == 'l') {
    return const RoutedAction(KeyAction.redraw);
  }
  return null;
}

RoutedAction? _composer(KeyEvent e) {
  if (e.key == Key.enter) {
    if (e.shift || e.alt || e.ctrl) {
      return const RoutedAction(KeyAction.newline);
    }
    return const RoutedAction(KeyAction.submit);
  }
  if (e.key == Key.char && e.ctrl && !e.alt) {
    return switch (e.char) {
      'j' => const RoutedAction(KeyAction.newline),
      'd' => const RoutedAction(KeyAction.quit),
      'w' => const RoutedAction(KeyAction.deleteWordBackward),
      _ => null,
    };
  }
  if ((e.ctrl || e.alt) && !(e.ctrl && e.alt)) {
    if (e.key == Key.left) return const RoutedAction(KeyAction.wordLeft);
    if (e.key == Key.right) return const RoutedAction(KeyAction.wordRight);
  }
  if (e.alt && !e.ctrl) {
    if (e.key == Key.up) return const RoutedAction(KeyAction.pullQueued);
    if (e.key == Key.backspace) {
      return const RoutedAction(KeyAction.deleteWordBackward);
    }
    if (e.key == Key.char) {
      return switch (e.char) {
        'm' => const RoutedAction(KeyAction.steer),
        'u' => const RoutedAction(KeyAction.undeliveredSteers),
        'e' => const RoutedAction(KeyAction.expandChip),
        '/' => const RoutedAction(KeyAction.search),
        _ => null,
      };
    }
    return null;
  }
  return switch (e.key) {
    Key.up => const RoutedAction(KeyAction.historyUp),
    Key.down => const RoutedAction(KeyAction.historyDown),
    Key.left => const RoutedAction(KeyAction.cursorLeft),
    Key.right => const RoutedAction(KeyAction.cursorRight),
    Key.home => const RoutedAction(KeyAction.lineStart),
    Key.end => const RoutedAction(KeyAction.lineEnd),
    Key.backspace => const RoutedAction(KeyAction.deleteBackward),
    Key.delete => const RoutedAction(KeyAction.deleteForward),
    Key.tab => const RoutedAction(KeyAction.insertText, text: '\t'),
    Key.char when !e.ctrl => RoutedAction(KeyAction.insertText, text: e.char),
    _ => null,
  };
}

RoutedAction? _prompt(KeyEvent e) {
  if (e.ctrl || e.alt) return null;
  if (e.key == Key.enter) {
    return e.shift ? null : const RoutedAction(KeyAction.choose);
  }
  if (e.key == Key.up || e.key == Key.left) {
    return const RoutedAction(KeyAction.selectPrevious);
  }
  if (e.key == Key.down || e.key == Key.right) {
    return const RoutedAction(KeyAction.selectNext);
  }
  final c = e.char;
  if (e.key == Key.char && c != null && c.length == 1) {
    final digit = c.codeUnitAt(0) - 0x30;
    if (digit >= 1 && digit <= 9) {
      return RoutedAction(KeyAction.chooseNumber, number: digit);
    }
  }
  return null;
}

RoutedAction? _overlay(KeyEvent e) {
  if (e.ctrl || e.alt) return null;
  return switch (e.key) {
    Key.enter when !e.shift => const RoutedAction(KeyAction.choose),
    Key.up => const RoutedAction(KeyAction.selectPrevious),
    Key.down => const RoutedAction(KeyAction.selectNext),
    Key.backspace => const RoutedAction(KeyAction.deleteBackward),
    Key.char => RoutedAction(KeyAction.insertText, text: e.char),
    _ => null,
  };
}

/// A chord the key map binds, with the action it reaches in each layer.
final class Chord {
  const Chord(this.name, this.layers);

  /// The chord as the key table names it.
  final String name;

  /// The expected action per layer; a missing layer means unbound there.
  final Map<InputLayer, KeyAction> layers;
}

/// The chords gate G2 checks on every terminal, in the key table's order.
const qualifiedChords = <Chord>[
  Chord('Enter', {
    InputLayer.composer: KeyAction.submit,
    InputLayer.prompt: KeyAction.choose,
    InputLayer.overlay: KeyAction.choose,
  }),
  Chord('Shift+Enter', {InputLayer.composer: KeyAction.newline}),
  Chord('Ctrl+J', {InputLayer.composer: KeyAction.newline}),
  Chord('Alt+M', {InputLayer.composer: KeyAction.steer}),
  Chord('Alt+U', {InputLayer.composer: KeyAction.undeliveredSteers}),
  Chord('Alt+E', {InputLayer.composer: KeyAction.expandChip}),
  Chord('Alt+Up', {InputLayer.composer: KeyAction.pullQueued}),
  Chord('Alt+/', {InputLayer.composer: KeyAction.search}),
  Chord('Alt+L', {
    InputLayer.composer: KeyAction.redraw,
    InputLayer.prompt: KeyAction.redraw,
    InputLayer.overlay: KeyAction.redraw,
  }),
  Chord('Esc', {
    InputLayer.composer: KeyAction.escape,
    InputLayer.prompt: KeyAction.escape,
    InputLayer.overlay: KeyAction.escape,
  }),
  Chord('Ctrl+C', {
    InputLayer.composer: KeyAction.cancel,
    InputLayer.prompt: KeyAction.cancel,
    InputLayer.overlay: KeyAction.cancel,
    InputLayer.tooSmall: KeyAction.cancel,
  }),
  Chord('Ctrl+O', {
    InputLayer.composer: KeyAction.detailOrFold,
    InputLayer.prompt: KeyAction.detailOrFold,
    InputLayer.overlay: KeyAction.detailOrFold,
  }),
  Chord('Ctrl+D', {InputLayer.composer: KeyAction.quit}),
  Chord('PgUp', {
    InputLayer.composer: KeyAction.pageUp,
    InputLayer.prompt: KeyAction.pageUp,
    InputLayer.overlay: KeyAction.pageUp,
  }),
  Chord('PgDn', {
    InputLayer.composer: KeyAction.pageDown,
    InputLayer.prompt: KeyAction.pageDown,
    InputLayer.overlay: KeyAction.pageDown,
  }),
  Chord('Ctrl+Up', {
    InputLayer.composer: KeyAction.lineUp,
    InputLayer.prompt: KeyAction.lineUp,
    InputLayer.overlay: KeyAction.lineUp,
  }),
  Chord('Ctrl+Down', {
    InputLayer.composer: KeyAction.lineDown,
    InputLayer.prompt: KeyAction.lineDown,
    InputLayer.overlay: KeyAction.lineDown,
  }),
  Chord('Ctrl+Home', {
    InputLayer.composer: KeyAction.scrollTop,
    InputLayer.prompt: KeyAction.scrollTop,
    InputLayer.overlay: KeyAction.scrollTop,
  }),
  Chord('Ctrl+End', {
    InputLayer.composer: KeyAction.scrollEnd,
    InputLayer.prompt: KeyAction.scrollEnd,
    InputLayer.overlay: KeyAction.scrollEnd,
  }),
];
