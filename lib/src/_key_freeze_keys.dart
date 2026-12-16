//.title
// ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓
//
// Copyright © dev-cetera.com & contributors.
//
// The use of this source code is governed by an MIT-style license described in
// the LICENSE file located in this project's root directory.
//
// See: https://opensource.org/license/mit
//
// ▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓▓
//.title~

import '/key_flow.dart';
import '_key_freeze_guard.dart';
import '_key_platform_answer.dart';
import '_key_player.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Keeps the person's keys inside the free places while the app is frozen.
/// Internal: not exported.
///
/// A key goes to the focused control and what is around it up to the edge of
/// the free place, no further: no shortcut of the app's hears it. The usual
/// keys of a field or a button (Backspace, Enter, Space) are set up at the
/// top of the app, so those found there still do what the control itself
/// does with them. Tab goes round the free places.
final class KeyFreezeKeys {
  final FocusNode root;

  KeyFreezeKeys({required this.root});

  KeyFreezeGuard? _guard;
  final _answer = KeyPlatformAnswer();

  void start(KeyFreezeGuard guard) {
    _guard = guard;
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    FocusManager.instance.addListener(keepTypingInside);
    _answer.start();
  }

  void stop() {
    _guard = null;
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    FocusManager.instance.removeListener(keepTypingInside);
    _answer.stop();
  }

  /// Takes the focus from a field outside the free places: what is typed on
  /// a phone's keyboard comes as text, not as keys. A script may type
  /// anywhere, so not while one plays.
  void keepTypingInside() {
    final guard = _guard;
    if (guard == null || guard.player.isPlaying) return;
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || !_isHere(focus)) return;
    final field = KeyPlayer.focusedField();
    if (field != null && guard.areaAround(field.context) == null) {
      root.requestFocus();
    }
  }

  // ── Keys ──────────────────────────────────────────────────────────────────

  KeyEventResult _onKey(KeyEvent event) {
    final guard = _guard;
    final focus = FocusManager.instance.primaryFocus;
    if (guard == null || focus == null || !_isHere(focus)) {
      return KeyEventResult.ignored;
    }
    final result = _deliver(guard, focus, event);
    if (result != KeyEventResult.handled) _answer.leaveToPlatform();
    return KeyEventResult.handled;
  }

  /// Whether [focus] is in this [KeyFlow], or around it, where Tab would
  /// lead into it: not in another window.
  bool _isHere(FocusNode focus) {
    return focus == root ||
        focus.ancestors.contains(root) ||
        root.ancestors.contains(focus);
  }

  KeyEventResult _deliver(
    KeyFreezeGuard guard,
    FocusNode focus,
    KeyEvent event,
  ) {
    if (event is! KeyUpEvent) {
      final stroke = KeyStroke.fromEvent(event);
      if (guard.player.personStops &&
          stroke.isBare(LogicalKeyboardKey.escape)) {
        guard.player.stop();
        return KeyEventResult.handled;
      }
      if (stroke.logical == LogicalKeyboardKey.tab &&
          !stroke.meta &&
          !stroke.control &&
          !stroke.alt) {
        _moveFocus(guard, backwards: stroke.shift);
        return KeyEventResult.handled;
      }
    }
    final context = focus.context;
    final area = context == null ? null : guard.areaAround(context);
    if (context == null || area == null) {
      // The platform would type into a field a script has focused.
      return KeyPlayer.focusedField() == null
          ? KeyEventResult.skipRemainingHandlers
          : KeyEventResult.handled;
    }
    for (final node in [focus, ...focus.ancestors]) {
      final around = node.context;
      if (around == null || guard.areaAround(around) == null) break;
      final result = node.onKeyEvent?.call(node, event);
      if (result != null && result != KeyEventResult.ignored) return result;
    }
    return _runInside(context, area, event);
  }

  /// Does what the shortcuts outside [area] say [event] means, where the
  /// focused control itself, at [focused], is what does it.
  KeyEventResult _runInside(
    BuildContext focused,
    Element area,
    KeyEvent event,
  ) {
    var result = KeyEventResult.ignored;
    area.visitAncestorElements((element) {
      final widget = element.widget;
      if (widget is! Shortcuts) return true;
      for (final MapEntry(key: keys, value: meaning)
          in widget.shortcuts.entries) {
        if (!keys.accepts(event, HardwareKeyboard.instance)) continue;
        result = _invokeInside(focused, area, meaning);
        break;
      }
      return result == KeyEventResult.ignored;
    });
    return result;
  }

  static KeyEventResult _invokeInside(
    BuildContext focused,
    Element area,
    Intent meaning,
  ) {
    final intents = meaning is PrioritizedIntents
        ? meaning.orderedIntents
        : [meaning];
    for (final intent in intents) {
      if (!_actsInside(focused, area, intent)) continue;
      final action = Actions.maybeFind<Intent>(focused, intent: intent)!;
      final (enabled, value) = Actions.of(
        focused,
      ).invokeActionIfEnabled(action, intent, focused);
      if (enabled) return action.toKeyEventResult(intent, value);
    }
    return KeyEventResult.ignored;
  }

  /// Whether something from [focused] out to [area] acts on [intent].
  static bool _actsInside(BuildContext focused, Element area, Intent intent) {
    var found = false;
    bool visit(Element element) {
      final widget = element.widget;
      found =
          widget is Actions && widget.actions.containsKey(intent.runtimeType);
      return !found && !identical(element, area);
    }

    if (visit(focused as Element)) focused.visitAncestorElements(visit);
    return found;
  }

  /// Moves the focus to the next control in the free places, in reading
  /// order, round and round.
  void _moveFocus(KeyFreezeGuard guard, {required bool backwards}) {
    final controls = [
      for (final node in root.traversalDescendants)
        if (node is! FocusScopeNode)
          if (node.context case final context?
              when KeyAnchorRegistry.isShowing(context) &&
                  guard.areaAround(context) != null)
            node,
    ];
    if (controls.isEmpty) return;
    controls.sort((a, b) {
      final byTop = a.rect.top.compareTo(b.rect.top);
      return byTop != 0 ? byTop : a.rect.left.compareTo(b.rect.left);
    });
    final at = controls.indexWhere((node) => node.hasPrimaryFocus);
    final next = switch (backwards) {
      false => (at + 1) % controls.length,
      true => (at < 0 ? controls.length : at) - 1,
    };
    // Back from the first is the last.
    controls[next % controls.length].requestFocus();
  }
}
