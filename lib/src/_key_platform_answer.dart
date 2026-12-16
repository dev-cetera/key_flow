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

// Flutter marks the one handler that answers the platform as deprecated, with
// nothing yet in its place. Kept to this file so only it changes then.
// ignore_for_file: deprecated_member_use

import '/key_flow.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Lets a key be stopped inside the app and still be left to the platform.
/// Internal: not exported.
///
/// An early key handler can only stop a key by saying it was handled, and the
/// platform then does nothing with it: no letter typed in a field, no
/// quitting with Cmd+Q. This puts the answer right.
final class KeyPlatformAnswer {
  KeyMessageHandler? _focusManager;
  var _left = false;

  void start() {
    final keys = ServicesBinding.instance.keyEventManager;
    _focusManager = keys.keyMessageHandler;
    keys.keyMessageHandler = _onMessage;
  }

  void stop() {
    final keys = ServicesBinding.instance.keyEventManager;
    // If something has wrapped it since, it stays, and changes no answer.
    if (keys.keyMessageHandler == _onMessage) {
      keys.keyMessageHandler = _focusManager;
    }
  }

  /// The key being handled is the platform's, though no more of the app is to
  /// hear it.
  void leaveToPlatform() => _left = true;

  bool _onMessage(KeyMessage message) {
    _left = false;
    final handled = _focusManager?.call(message) ?? false;
    return handled && !_left;
  }
}
