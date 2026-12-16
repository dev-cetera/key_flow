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

import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';

import '_key_freeze_guard.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Lets a screen reader read everything but act only on the free places
/// while the app is frozen. Internal: not exported.
final class KeyFreezeScreenReader {
  KeyFreezeGuard? _guard;
  ui.SemanticsActionEventCallback? _appHandler;

  void start(KeyFreezeGuard guard) {
    _guard = guard;
    final dispatcher = SemanticsBinding.instance.platformDispatcher;
    _appHandler = dispatcher.onSemanticsActionEvent;
    dispatcher.onSemanticsActionEvent = _onAction;
  }

  void stop() {
    _guard = null;
    final dispatcher = SemanticsBinding.instance.platformDispatcher;
    // If something has wrapped it since, it stays, and lets all through.
    if (dispatcher.onSemanticsActionEvent == _onAction) {
      dispatcher.onSemanticsActionEvent = _appHandler;
    }
  }

  void _onAction(ui.SemanticsActionEvent event) {
    final guard = _guard;
    if (guard == null) {
      _appHandler?.call(event);
      return;
    }
    final held = switch (event.type) {
      SemanticsAction.tap => Duration.zero,
      SemanticsAction.longPress => kLongPressTimeout,
      _ => null,
    };
    final area = _areaOf(guard, event);
    if (area == null) {
      if (held != null) guard.freeze.onRefused?.call();
      return;
    }
    _appHandler?.call(event);
    final spot = area.spot;
    if (held != null && spot != null) guard.freeze.onPress?.call(spot, held);
  }

  /// The free place that holds the whole of the node [event] acts on.
  static KeyFreeArea? _areaOf(
    KeyFreezeGuard guard,
    ui.SemanticsActionEvent event,
  ) {
    final node = _rectOf(event.nodeId, event.viewId);
    if (node == null) return null;
    final area = guard.areaAt(node.center, event.viewId);
    if (area == null) return null;
    final box = MatrixUtils.transformRect(
      area.box.getTransformTo(null),
      Offset.zero & area.box.size,
    ).inflate(1);
    final holdsAll =
        box.contains(node.topLeft) && box.contains(node.bottomRight);
    return holdsAll ? area : null;
  }

  /// Where the semantics node [nodeId] is, in logical pixels.
  static Rect? _rectOf(int nodeId, int viewId) {
    for (final view in RendererBinding.instance.renderViews) {
      final root = view.owner?.semanticsOwner?.rootSemanticsNode;
      if (view.flutterView.viewId != viewId || root == null) continue;
      Rect? found;
      bool visit(SemanticsNode node, Matrix4 parentTransform) {
        final own = node.transform;
        final transform = own == null
            ? parentTransform
            : (parentTransform.clone()..multiply(own));
        if (node.id == nodeId) {
          found = MatrixUtils.transformRect(transform, node.rect);
        } else {
          node.visitChildren((child) => visit(child, transform));
        }
        return found == null;
      }

      // The root is in physical pixels.
      final scale = 1 / view.flutterView.devicePixelRatio;
      visit(root, Matrix4.diagonal3Values(scale, scale, 1));
      return found;
    }
    return null;
  }
}
