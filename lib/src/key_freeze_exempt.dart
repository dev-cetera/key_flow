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
import '_key_hit_tests.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Keeps [child] working while the app is frozen by
/// [KeyFlowController.freeze]: a tour's Skip button, the bar it talks from.
///
/// The person presses it, moves the focus to it and types in it as ever.
/// What code presses ([KeyFlowController.play], [KeyFlowController.press])
/// goes through it to the place named under it, so a layer over a place can
/// look at the person's press first and then pass it on. With nothing frozen
/// it does nothing.
class KeyFreezeExempt extends StatelessWidget {
  /// What keeps working.
  final Widget child;

  const KeyFreezeExempt({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return _KeyFreezeExemptBox(
      hitTests: KeyFlow.maybeOf(context)?.anchors.hitTests,
      child: child,
    );
  }
}

class _KeyFreezeExemptBox extends SingleChildRenderObjectWidget {
  final KeyHitTests? hitTests;

  const _KeyFreezeExemptBox({required this.hitTests, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderKeyFreezeExempt(hitTests);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderKeyFreezeExempt renderObject,
  ) {
    renderObject.hitTests = hitTests;
  }
}
