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

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';

import '/key_flow.dart';
import '_key_hit_tests.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Around everything a [KeyFlow] shows: lets the person's pointers through
/// only to the free places while the app is frozen. With nothing frozen it is
/// as good as not there. Internal: not exported.
class KeyFreezeBarrier extends SingleChildRenderObjectWidget {
  final KeyHitTests hitTests;

  const KeyFreezeBarrier({
    super.key,
    required this.hitTests,
    required super.child,
  });

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderKeyFreezeBarrier(hitTests);

  @override
  void updateRenderObject(
    BuildContext context,
    // ignore: library_private_types_in_public_api
    _RenderKeyFreezeBarrier renderObject,
  ) {
    renderObject.hitTests = hitTests;
  }
}

class _RenderKeyFreezeBarrier extends RenderProxyBox {
  KeyHitTests hitTests;

  _RenderKeyFreezeBarrier(this.hitTests);

  /// Decides where a press goes as it begins. Flutter then sends the rest of
  /// it, the moves and the up, to the same place.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final guard = hitTests.guard;
    if (guard == null || hitTests.isOpen) {
      return super.hitTest(result, position: position);
    }
    final point = localToGlobal(position);
    if (guard.player.hoversAt(point)) {
      return super.hitTest(result, position: position);
    }
    final viewId = KeyAnchorRegistry.viewOf(this)!.flutterView.viewId;
    final area = guard.areaAt(point, viewId);
    if (area == null) {
      result.add(_RefusedEntry(this, position));
      // Not a hit, so a menu or field around the app's free place does not
      // take it for a press outside and close.
      return false;
    }
    final spot = area.spot;
    if (spot != null) result.add(_SpotEntry(this, position, spot));
    return super.hitTest(result, position: position);
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry entry) {
    final freeze = hitTests.guard?.freeze;
    if (freeze == null) return;
    switch (entry) {
      case _RefusedEntry():
        if (event is PointerDownEvent) freeze.onRefused?.call();
      case _SpotEntry(:final spot):
        if (event is PointerDownEvent && event.buttons == kPrimaryButton) {
          entry.pressedAt = event.timeStamp;
        } else if (event is PointerUpEvent) {
          final pressedAt = entry.pressedAt;
          if (pressedAt == null) return;
          final rect = KeyAnchorRegistry.rectOf(spot.context) ?? spot.rect;
          if (!rect.contains(event.position)) return;
          freeze.onPress?.call(spot, event.timeStamp - pressedAt);
        }
    }
  }
}

/// A press held back.
class _RefusedEntry extends BoxHitTestEntry {
  _RefusedEntry(super.target, super.localPosition);
}

/// A press let through to an excepted spot.
class _SpotEntry extends BoxHitTestEntry {
  final KeySpot spot;

  /// When it began, once it has.
  Duration? pressedAt;

  _SpotEntry(super.target, super.localPosition, this.spot);
}
