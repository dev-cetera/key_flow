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

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// One thing on screen as the accessibility tree has it: what it says, what
/// it is, where it is and what can be done to it. What [readScreen] gives an
/// agent that cannot see the window, such as one driving a desktop app
/// through [KeyFlow.localBridge].
@immutable
final class KeyScreenItem {
  /// The semantics node's id.
  final int nodeId;

  /// What it says or is called.
  final String label;

  /// Its value: a field's text, a slider's position, a linked control's
  /// shortcut on macOS.
  final String value;

  /// What pressing it does, when it says.
  final String hint;

  /// Its tooltip.
  final String tooltip;

  /// Where it is, in the logical pixels of its window.
  final Rect rect;

  /// What it is: `button`, `textField`, `link`, `header`, `image`, `slider`,
  /// or empty for text and containers.
  final List<String> roles;

  /// Its states that apply: `checked`/`unchecked`/`mixed`, `selected`,
  /// `disabled`, `focused`, `expanded`/`collapsed`, `on`/`off`, `obscured`,
  /// `readOnly`.
  final List<String> states;

  /// What can be done to it: `tap`, `longPress`, `setText`, `increase`, …
  final List<String> actions;

  /// The id of the window it is in.
  final int viewId;

  const KeyScreenItem._({
    required this.nodeId,
    required this.label,
    required this.value,
    required this.hint,
    required this.tooltip,
    required this.rect,
    required this.roles,
    required this.states,
    required this.actions,
    required this.viewId,
  });

  /// It as plain data, leaving out what is empty.
  Map<String, Object?> toJson() {
    return {
      'node': nodeId,
      if (label.isNotEmpty) 'label': label,
      if (value.isNotEmpty) 'value': value,
      if (hint.isNotEmpty) 'hint': hint,
      if (tooltip.isNotEmpty) 'tooltip': tooltip,
      if (roles.isNotEmpty) 'roles': roles,
      if (states.isNotEmpty) 'states': states,
      if (actions.isNotEmpty) 'actions': actions,
      'rect': [
        for (final n in [rect.left, rect.top, rect.width, rect.height])
          double.parse(n.toStringAsFixed(1)),
      ],
      'view': viewId,
    };
  }

  @override
  String toString() => 'KeyScreenItem(${toJson()})';
}

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Everything on screen that says something or can be acted on, in every
/// window, in the accessibility tree's order (reading order): text, buttons,
/// fields with their text, switches with their state. Hidden and invisible
/// nodes are left out, and so are empty containers and nodes that only
/// repeat the one listed above them in the same place (a button's tooltip).
///
/// Throws a [StateError] while semantics are off: a [KeyFlow] with a
/// [KeyFlow.localBridge] keeps them on; elsewhere hold a
/// `SemanticsBinding.instance.ensureSemantics()` handle.
List<KeyScreenItem> readScreen() {
  final items = <KeyScreenItem>[];
  var sawTree = false;
  for (final view in RendererBinding.instance.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root == null) continue;
    sawTree = true;
    // Semantics rects are in physical pixels at the root; report logical
    // ones, like the spots of KeyAnchor.
    final ratio = view.flutterView.devicePixelRatio;
    void visit(
      SemanticsNode node,
      Matrix4 parentTransform,
      KeyScreenItem? listedAbove,
    ) {
      if (node.isInvisible) return;
      final data = node.getSemanticsData();
      if (data.flagsCollection.isHidden) return;
      final transform = node.transform == null
          ? parentTransform
          : (parentTransform.clone()..multiply(node.transform!));
      final item = _itemOf(
        node,
        data,
        MatrixUtils.transformRect(transform, node.rect),
        ratio,
        view.flutterView.viewId,
      );
      final listed = item != null && !_repeats(item, listedAbove);
      if (listed) items.add(item);
      node.visitChildren((child) {
        visit(child, transform, listed ? item : listedAbove);
        return true;
      });
    }

    visit(root, Matrix4.identity(), null);
  }
  if (!sawTree) {
    throw StateError(
      'Semantics are off, so the screen cannot be read: hold a '
      'SemanticsBinding.instance.ensureSemantics() handle',
    );
  }
  return items;
}

KeyScreenItem? _itemOf(
  SemanticsNode node,
  SemanticsData data,
  Rect physicalRect,
  double ratio,
  int viewId,
) {
  final flags = data.flagsCollection;
  final roles = [
    if (flags.isButton) 'button',
    if (flags.isTextField) 'textField',
    if (flags.isLink) 'link',
    if (flags.isHeader) 'header',
    if (flags.isImage) 'image',
    if (flags.isSlider) 'slider',
  ];
  final states = [
    ...switch (flags.isChecked) {
      ui.CheckedState.none => const <String>[],
      ui.CheckedState.isTrue => const ['checked'],
      ui.CheckedState.isFalse => const ['unchecked'],
      ui.CheckedState.mixed => const ['mixed'],
    },
    if (flags.isSelected == ui.Tristate.isTrue) 'selected',
    if (flags.isEnabled == ui.Tristate.isFalse) 'disabled',
    if (flags.isFocused == ui.Tristate.isTrue) 'focused',
    ...switch (flags.isExpanded) {
      ui.Tristate.none => const <String>[],
      ui.Tristate.isTrue => const ['expanded'],
      ui.Tristate.isFalse => const ['collapsed'],
    },
    ...switch (flags.isToggled) {
      ui.Tristate.none => const <String>[],
      ui.Tristate.isTrue => const ['on'],
      ui.Tristate.isFalse => const ['off'],
    },
    if (flags.isObscured) 'obscured',
    if (flags.isReadOnly) 'readOnly',
  ];
  final actions = [
    for (final action in SemanticsAction.values)
      if (data.hasAction(action) && !_kQuietActions.contains(action))
        action.name,
  ];
  final hasWords = [
    data.label,
    data.value,
    data.hint,
    data.tooltip,
  ].any((text) => text.trim().isNotEmpty);
  if (!hasWords && roles.isEmpty && actions.isEmpty) return null;
  return KeyScreenItem._(
    nodeId: node.id,
    label: data.label,
    value: data.value,
    hint: data.hint,
    tooltip: data.tooltip,
    rect: Rect.fromLTRB(
      physicalRect.left / ratio,
      physicalRect.top / ratio,
      physicalRect.right / ratio,
      physicalRect.bottom / ratio,
    ),
    roles: roles,
    states: states,
    actions: actions,
    viewId: viewId,
  );
}

/// Whether [item] only repeats [above], the nearest item listed above it:
/// the same place, and no words, role, state or action of its own. A
/// button's tooltip text and the inner node of an icon button are such.
bool _repeats(KeyScreenItem item, KeyScreenItem? above) {
  if (above == null) return false;
  bool same(double a, double b) => (a - b).abs() < 0.5;
  final (r, a) = (item.rect, above.rect);
  if (!same(r.left, a.left) ||
      !same(r.top, a.top) ||
      !same(r.width, a.width) ||
      !same(r.height, a.height)) {
    return false;
  }
  bool saysNothingNew(String text, String aboveText) =>
      text.isEmpty || aboveText.contains(text);
  return saysNothingNew(item.label, above.label) &&
      saysNothingNew(item.value, above.value) &&
      saysNothingNew(item.hint, above.hint) &&
      saysNothingNew(item.tooltip, '${above.tooltip} ${above.label}') &&
      above.roles.toSet().containsAll(item.roles) &&
      above.states.toSet().containsAll(item.states) &&
      above.actions.toSet().containsAll(item.actions);
}

/// Actions too common or too internal to tell an agent about: every
/// scrollable and focusable node has them.
const _kQuietActions = {
  SemanticsAction.didGainAccessibilityFocus,
  SemanticsAction.didLoseAccessibilityFocus,
  SemanticsAction.showOnScreen,
  SemanticsAction.focus,
};
