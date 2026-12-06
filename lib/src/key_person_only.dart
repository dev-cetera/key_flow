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
import '_key_person_only_registry.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Keeps the controls inside [child] for the person alone: approving what an
/// agent asks for, answering a question the app puts to the person, a switch
/// that stops every agent.
///
/// The person presses them as any other control, with the pointer, Tab and
/// Enter, or a screen reader. Agents cannot:
///
/// - jump mode puts no letters on them, as [KeyJumpExclude] does;
/// - a script played for an agent (through a bridge, or
///   [KeyFlowController.play] with `byAgent: true`) fails on a press, a drag
///   or typing that would land on one, and on typing while one has the focus;
/// - the bridge's `act` refuses a control on screen inside one.
///
/// Give the commands such controls run no keys and
/// `hiddenFrom: {KeySurface.agents}`: an agent's [KeyFlowController.run],
/// its tools and the keys its scripts press then never reach them either.
class KeyPersonOnly extends StatefulWidget {
  /// The controls to keep for the person.
  final Widget child;

  const KeyPersonOnly({super.key, required this.child});

  /// Whether [context] is inside a [KeyPersonOnly].
  static bool contains(BuildContext context) {
    return context.findAncestorWidgetOfExactType<KeyPersonOnly>() != null;
  }

  @override
  State<KeyPersonOnly> createState() => _KeyPersonOnlyState();
}

class _KeyPersonOnlyState extends State<KeyPersonOnly> {
  KeyPersonOnlyRegistry? _registry;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final registry = KeyFlow.maybeOf(context)?.personOnly;
    if (!identical(registry, _registry)) {
      _registry?.remove(context as Element);
      _registry = registry;
      registry?.add(context as Element);
    }
  }

  @override
  void dispose() {
    _registry?.remove(context as Element);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
