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

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// How long a macOS app has to turn accessibility on at launch (the
/// `AXEnhancedUserInterface` notice in `MainFlutterWindow.swift` arrives a
/// moment after the first frames).
const kMacAccessibilityGrace = Duration(seconds: 2);

/// Completes with true once the platform has turned semantics on, or with
/// false when [within] passes first.
Future<bool> platformSemanticsOn({Duration within = kMacAccessibilityGrace}) {
  final binding = SemanticsBinding.instance;
  if (binding.platformDispatcher.semanticsEnabled) return Future.value(true);
  final on = Completer<bool>();
  void listener() {
    if (binding.platformDispatcher.semanticsEnabled && !on.isCompleted) {
      on.complete(true);
    }
  }

  binding.addSemanticsEnabledListener(listener);
  final timer = Timer(within, () {
    if (!on.isCompleted) on.complete(false);
  });
  return on.future.whenComplete(() {
    timer.cancel();
    binding.removeSemanticsEnabledListener(listener);
  });
}

/// Keeps semantics on for key_flow's own reading of the screen, safely on
/// macOS.
///
/// Flutter's macOS engine builds its accessibility tree from the semantics
/// updates it receives after the platform turns accessibility on. If the
/// app's own handle turned semantics on first, the framework has already sent
/// the whole tree, which the engine dropped, and from then on sends only what
/// changed: the engine's tree misses nodes, logs "Failed to update
/// ui::AXTree" and can crash (a segfault in
/// `AccessibilityBridge::CreateRemoveReparentedNodesUpdate`). So on macOS the
/// handle is taken only once the platform's semantics are on, when taking it
/// changes nothing. An app that never turns accessibility on (no
/// `AXEnhancedUserInterface` notice) gets the handle after
/// [kMacAccessibilityGrace] with a loud note: VoiceOver started later may then
/// misbehave.
Future<SemanticsHandle> holdSemanticsSafely() async {
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
    final on = await platformSemanticsOn();
    if (!on) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: StateError(
            'macOS did not turn accessibility on, so key_flow turned semantics '
            'on itself: a screen reader started later may then see a broken '
            'tree, and Flutter may crash. $kMacAccessibilityFix',
          ),
          library: 'key_flow',
          context: ErrorDescription(
            'while turning semantics on to read the screen',
          ),
        ),
      );
    }
  }
  return SemanticsBinding.instance.ensureSemantics();
}

/// What a macOS app adds so accessibility clients other than VoiceOver see
/// its controls.
const kMacAccessibilityFix =
    'Add to macos/Runner/MainFlutterWindow.swift, after '
    'RegisterGeneratedPlugins: DispatchQueue.main.async { '
    'NotificationCenter.default.post(name: NSNotification.Name('
    '"NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification"), '
    'object: NSApp, userInfo: ["AXEnhancedUserInterface": true]) }';
