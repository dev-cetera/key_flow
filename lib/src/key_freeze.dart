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

import 'package:meta/meta.dart';

import '/key_flow.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// An app locked except for a few marked places, until [release]; see
/// [KeyFlowController.freeze].
final class KeyFreeze {
  /// Made by [KeyFlowController.freeze].
  @internal
  KeyFreeze({
    required Set<String> except,
    required this.onRefused,
    required this.onPress,
    required VoidCallback onChanged,
    required VoidCallback onReleased,
  }) : _onChanged = onChanged,
       _onReleased = onReleased {
    _setExcept(except);
  }

  /// See [KeyFlowController.freeze].
  @internal
  final VoidCallback? onRefused;

  /// See [KeyFlowController.freeze].
  @internal
  final void Function(KeySpot spot, Duration held)? onPress;

  final VoidCallback _onChanged;
  final VoidCallback _onReleased;

  late Set<String> _except;
  late List<KeyPlace> _places;
  var _isReleased = false;

  /// The places the person still reaches, as [KeyFlowController.findSpot]
  /// takes them. Set it to move on to others without releasing; a press the
  /// person has begun still ends where it began.
  Set<String> get except => _except;

  set except(Set<String> places) {
    _setExcept(places);
    if (!_isReleased) _onChanged();
  }

  void _setExcept(Set<String> places) {
    _places = [for (final place in places) KeyPlace.parse(place)];
    _except = Set.unmodifiable(places);
  }

  /// [except], read.
  @internal
  List<KeyPlace> get places => _places;

  /// Whether the app is free again: after [release], or once its [KeyFlow]
  /// is gone.
  bool get isReleased => _isReleased;

  /// Frees the app. Does nothing the second time.
  void release() {
    if (_isReleased) return;
    _isReleased = true;
    _onReleased();
  }
}
