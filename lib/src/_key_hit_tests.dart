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

import 'package:flutter/rendering.dart';

import '/key_flow.dart';
import '_key_freeze_guard.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// How pointers find what they press under a [KeyFlow], and who is pressing:
/// the person, whom a [KeyFreeze] holds back, or code, whom it does not.
/// Internal: not exported.
final class KeyHitTests {
  /// What holds the person back, or null while nothing is frozen.
  KeyFreezeGuard? guard;

  /// Whether the app is frozen.
  bool get isFrozen => guard != null;

  /// Whether code is pressing or looking, not the person.
  bool get isOpen => _isOpen;
  var _isOpen = false;
  RenderObject? _target;

  /// Runs [body] with its hit tests going through a freeze, and through any
  /// [KeyFreezeExempt] that [target], the place meant, is not itself in.
  T open<T>(T Function() body, {RenderObject? target}) {
    final (wasOpen, previousTarget) = (_isOpen, _target);
    _isOpen = true;
    _target = target;
    try {
      return body();
    } finally {
      _isOpen = wasOpen;
      _target = previousTarget;
    }
  }

  /// What a press at [position] in the window [viewId] lands on as if
  /// nothing were frozen, the innermost first; see [open] for [target].
  List<RenderObject> at(Offset position, int viewId, {RenderObject? target}) {
    final result = HitTestResult();
    open(
      () => WidgetsBinding.instance.hitTestInView(result, position, viewId),
      target: target,
    );
    return renderObjectsIn(result);
  }

  /// Whether the press being made goes through [exempt] to what is under it.
  bool goesThrough(RenderObject exempt) {
    final target = _target;
    return isFrozen && target != null && !isAtOrInside(target, exempt);
  }
}

/// Whether a press that went through [hits], the innermost first, reaches
/// [box]: something in it was hit, or only what is around it, as nothing in
/// it takes presses there. A see-through layer on top, such as the area a
/// card is dragged by, hands the press on and so covers nothing.
bool reaches(List<RenderObject> hits, RenderObject box) {
  if (hits.any((hit) => isAtOrInside(hit, box))) return true;
  return hits.isNotEmpty && isAtOrInside(box, hits.first);
}

/// Whether [node] is [outer] or somewhere inside it.
bool isAtOrInside(RenderObject node, RenderObject outer) {
  for (RenderObject? at = node; at != null; at = at.parent) {
    if (identical(at, outer)) return true;
  }
  return false;
}

/// Where a [KeyFreezeExempt] is on screen.
final class RenderKeyFreezeExempt extends RenderProxyBox {
  KeyHitTests? hitTests;

  RenderKeyFreezeExempt(this.hitTests);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (hitTests?.goesThrough(this) ?? false) return false;
    return super.hitTest(result, position: position);
  }
}

/// What [result] went through, the innermost first.
List<RenderObject> renderObjectsIn(HitTestResult result) {
  return [
    for (final entry in result.path) entry.target,
  ].whereType<RenderObject>().toList();
}
