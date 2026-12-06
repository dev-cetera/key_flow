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

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// The [KeyPersonOnly]s under a [KeyFlow], read through
/// [KeyFlowController.isPersonOnlyAt]. Internal: not exported.
final class KeyPersonOnlyRegistry {
  final _elements = <Element>{};

  void add(Element element) => _elements.add(element);

  void remove(Element element) => _elements.remove(element);

  /// Whether [point], in the logical pixels of the window [viewId], falls on
  /// a [KeyPersonOnly] that is on screen.
  bool covers(Offset point, int viewId) {
    for (final element in _elements) {
      if (!element.mounted) continue;
      final box = element.renderObject;
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final view = View.maybeOf(element);
      if (view == null || view.viewId != viewId) continue;
      final route = ModalRoute.of(element);
      if (route != null && !route.isCurrent) continue;
      final rect = MatrixUtils.transformRect(
        box.getTransformTo(null),
        Offset.zero & box.size,
      );
      if (rect.contains(point)) return true;
    }
    return false;
  }
}
