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

import 'package:flutter/scheduler.dart';

import '/key_flow.dart';
import '_key_freeze_keys.dart';
import '_key_freeze_screen_reader.dart';
import '_key_hit_tests.dart';
import '_key_player.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// A place the person reaches while the app is frozen: an excepted [spot],
/// or, with none, a [KeyFreezeExempt].
typedef KeyFreeArea = ({RenderBox box, KeySpot? spot});

/// Holds the person back while a [KeyFreeze] is in force: knows the places
/// still free, for the pointers (`KeyFreezeBarrier`), the keys
/// ([KeyFreezeKeys]) and screen readers ([KeyFreezeScreenReader]).
/// Internal: not exported.
final class KeyFreezeGuard {
  final KeyFreeze freeze;
  final KeyAnchorRegistry anchors;
  final KeyPlayer player;
  final KeyFreezeKeys _keys;
  final _screenReader = KeyFreezeScreenReader();

  /// [root] is the focus node around everything in the [KeyFlow].
  KeyFreezeGuard({
    required this.freeze,
    required this.anchors,
    required this.player,
    required FocusNode root,
  }) : _keys = KeyFreezeKeys(root: root);

  void start() {
    anchors.hitTests.guard = this;
    _keys.start(this);
    _screenReader.start(this);
    changed();
  }

  void stop() {
    _screenReader.stop();
    _keys.stop();
    anchors.hitTests.guard = null;
    _lookAgain();
  }

  /// The free places changed, or a script that could type anywhere ended.
  void changed() {
    _keys.keepTypingInside();
    _lookAgain();
  }

  /// What a resting mouse is over is worked out again after each frame.
  void _lookAgain() => SchedulerBinding.instance.ensureVisualUpdate();

  /// The free place a press at [point] in the window [viewId] lands on, or
  /// null when it lands on anything else.
  KeyFreeArea? areaAt(Offset point, int viewId) {
    final hit = anchors.hitTests.at(point, viewId).firstOrNull;
    if (hit == null) return null;
    for (RenderObject? at = hit; at != null; at = at.parent) {
      if (at is RenderKeyFreezeExempt) return (box: at, spot: null);
    }
    KeyFreeArea? innermost;
    for (final spot in freeze.places.expand(anchors.named)) {
      if (spot.viewId != viewId || !spot.rect.contains(point)) continue;
      final box = spot.context.findRenderObject()! as RenderBox;
      // Around it, when nothing inside it takes a press there.
      if (!isAtOrInside(hit, box) && !isAtOrInside(box, hit)) continue;
      final outer = innermost?.spot;
      if (outer == null || spot.within.length > outer.within.length) {
        innermost = (box: box, spot: spot);
      }
    }
    return innermost;
  }

  /// The outermost free place around [context], itself included, or null
  /// when it is in none.
  Element? areaAround(BuildContext context) {
    Element? area;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is KeyFreezeExempt ||
          widget is KeyAnchor &&
              freeze.places.any((place) => anchors.isNamed(element, place))) {
        area = element;
      }
    }

    visit(context as Element);
    context.visitAncestorElements((element) {
      visit(element);
      return true;
    });
    return area;
  }
}
