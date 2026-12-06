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
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '/key_flow.dart';
import '_local_bridge_stub.dart'
    if (dart.library.io) '_local_bridge_io.dart'
    as local;
import '_web_bridge_stub.dart'
    if (dart.library.js_interop) '_web_bridge_web.dart'
    as web;

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// What an agent outside the app can do through a bridge: read the commands,
/// the anchors and the screen, run commands, play and record scripts, and
/// (on a local bridge) take a screenshot. It drives the app by its commands
/// and anchors instead of guessing at pixels.
///
/// Two transports carry it:
///
/// - **On the web**, [KeyFlow.webBridge] puts it on `window`, for a browser
///   agent (such as Claude in Chrome) or a person at the console:
///   `await keyFlow.play({steps: [{do: 'tap', at: 'add'}]})`.
/// - **On desktop and mobile**, [KeyFlow.localBridge] serves it over HTTP on
///   127.0.0.1, for an agent with a shell (such as Claude Code):
///   `curl -X POST -H "Authorization: Bearer $TOKEN" $URL/spots`. Its address
///   and token are in a file only the user can read; see [KeyFlow.localBridge].
///
/// Scripts and args are given as objects or JSON text. A failure rejects the
/// promise (web) or answers with an error (local) saying what went wrong.
///
/// Whatever comes through a bridge is an agent's: it never runs a command
/// hidden from [KeySurface.agents], and never presses, drags or types on a
/// control inside a [KeyPersonOnly].
final class KeyFlowBridge {
  /// The controller it drives.
  final KeyFlowController controller;

  KeyFlowBridge(this.controller);

  /// Puts a bridge to [controller] on `window` as [name], on the web; does
  /// nothing elsewhere. Returns what takes it away again.
  static VoidCallback openOnWeb(
    KeyFlowController controller, {
    required String name,
  }) {
    return web.openWebBridge(KeyFlowBridge(controller), name);
  }

  /// Serves a bridge to [controller] on 127.0.0.1 and writes where to find
  /// it to `<directory>/<name>.json`, where dart:io is; does nothing on the
  /// web. Returns what closes it again. See [KeyFlow.localBridge].
  static VoidCallback openLocally(
    KeyFlowController controller, {
    required String name,
    String? directory,
  }) {
    return local.openLocalBridge(KeyFlowBridge(controller), name, directory);
  }

  /// Every call a bridge takes, in the order help lists them.
  static const calls = [
    KeyBridgeCall('help', '', 'these lines'),
    KeyBridgeCall(
      'commands',
      '',
      'what can run here (id, label, keys, params)',
    ),
    KeyBridgeCall('tools', '', 'the same as model tool definitions'),
    KeyBridgeCall(
      'spots',
      '',
      'anchors on screen (place, label, rect, reachable): what a script can '
          'point at, tap or type into',
    ),
    KeyBridgeCall(
      'screen',
      '',
      'everything on screen that says something or can be acted on, from '
          'the accessibility tree (label, value, roles, states, actions, rect)',
      onWeb: false,
    ),
    KeyBridgeCall(
      'screenshot',
      '',
      'the app as a PNG, at the window\'s pixel ratio',
      onWeb: false,
    ),
    KeyBridgeCall(
      'act',
      'node | label, index?, action?, text?',
      'does to one thing from screen what a screen reader would: tap (the '
          'default), longPress, setText (with text), focus, increase, '
          'decrease, scrollUp, scrollDown, scrollLeft, scrollRight, '
          'dismiss; found by its node, else by its label (exact, then the '
          'one that contains it; index for the n-th of several)',
      onWeb: false,
    ),
    KeyBridgeCall('run', 'id, args?', 'runs a command; resolves when done'),
    KeyBridgeCall('runTool', 'name, args?', 'runs a tool from tools()'),
    KeyBridgeCall(
      'play',
      'script',
      'plays a script; resolves "finished" or "stopped"',
    ),
    KeyBridgeCall('stop', '', 'stops a playing script'),
    KeyBridgeCall(
      'record',
      '',
      'starts recording presses, keys, typing, commands and played steps',
    ),
    KeyBridgeCall('note', 'text', 'adds a caption to the recording'),
    KeyBridgeCall(
      'recording',
      '',
      'the recording so far: {script, misses}, or null',
    ),
    KeyBridgeCall(
      'stopRecording',
      '',
      'stops it; returns {script, misses}, the script ready for play',
    ),
  ];

  /// How scripts and places are written, for either transport's help.
  static const _kScriptHelp = [
    'A script: {cursors?: [{id, kind: "mouse"|"touch", label?, color?}], '
        'speed?: 1, steps: [...]}',
    'Steps: {do: "point"|"tap", at}, {do: "hold", at, ms?}, '
        '{do: "drag", at, to | by: [dx, dy], holdMs?}, '
        '{do: "type", text, at?, submit?}, {do: "keys", keys: "meta+k"}, '
        '{do: "run", command, args?}, {do: "caption", text}, '
        '{do: "wait", ms}, {do: "waitFor", at, ms?}, '
        '{do: "scrollTo", at, within}, '
        '{do: "together", steps}; each acting step takes cursor?',
    'A place ("at"): an anchor id from spots, "row-2/tick" for the one '
        'inside "row-2", or "tick[1]" for the second in reading order',
  ];

  /// How to use the bridge on `window` as [name].
  String webHelp(String name) {
    return [
      for (final call in calls)
        if (call.onWeb)
          '$name.${call.name}(${call.params})  ${call.description}',
      ..._kScriptHelp,
    ].join('\n');
  }

  /// How to use the local bridge at [url].
  String localHelp(String url) {
    return [
      'Every call: POST $url/<call> with "Authorization: Bearer <token>" '
          'and a JSON object of its arguments (or nothing). The answer is '
          '{"result": ...}, or {"error": "..."} with status 400 (a bad call, '
          'or one that cannot run now), 401, 404 or 500; screenshot answers '
          'with the PNG itself.',
      for (final call in calls)
        'POST $url/${call.name}'
            '${call.params.isEmpty ? '' : ' {${call.params}}'}  '
            '${call.description}',
      ..._kScriptHelp,
    ].join('\n');
  }

  /// What can run here; see [KeyTree.toCommandList].
  List<Map<String, Object?>> commands() {
    return controller.currentTree.toCommandList();
  }

  /// The commands as tool definitions; see [KeyTree.toToolList].
  List<Map<String, Object?>> tools() => controller.currentTree.toToolList();

  /// The anchors on screen; see [KeyFlowController.spots].
  List<Map<String, Object?>> spots() {
    return [for (final spot in controller.spots) spot.toJson()];
  }

  /// What is on screen; see [readScreen].
  List<Map<String, Object?>> screen() {
    return [for (final item in readScreen()) item.toJson()];
  }

  /// The app as a PNG; see [KeyFlowController.screenshot].
  Future<Uint8List> screenshot() => controller.screenshot();

  /// Does [action] to one thing on screen, as a screen reader would, and
  /// says what it did once the app has drawn what followed. The thing is the
  /// item of [screen] with [node], else the one whose label is [label]
  /// ([index] for the n-th of several in reading order), else the one label
  /// that contains it.
  ///
  /// Throws an [ArgumentError] for an unknown action or a node not on
  /// screen, and a [StateError] when the label matches none or several, the
  /// thing is disabled or does not take the action, or it is kept for the
  /// person by [KeyPersonOnly].
  Future<String> act({
    int? node,
    String? label,
    int? index,
    String action = 'tap',
    String? text,
  }) async {
    final wanted = SemanticsAction.values
        .where((candidate) => candidate.name == action)
        .firstOrNull;
    if (wanted == null || !_kActs.contains(wanted)) {
      throw ArgumentError.value(
        action,
        'action',
        'use one of ${_kActs.map((a) => a.name).join(', ')}',
      );
    }
    if (wanted == SemanticsAction.setText && text == null) {
      throw ArgumentError.value(text, 'text', 'setText needs text');
    }
    var item = _itemFor(readScreen(), node: node, label: label, index: index);
    final name = item.label.isEmpty ? 'node ${item.nodeId}' : '"${item.label}"';
    // A text field takes setText only once it has the focus: tap it first,
    // as a screen reader does before typing.
    if (wanted == SemanticsAction.setText &&
        !item.actions.contains(wanted.name) &&
        item.roles.contains('textField') &&
        item.actions.contains(SemanticsAction.tap.name) &&
        !item.states.contains('disabled')) {
      await act(node: item.nodeId);
      // The field offers setText once a frame shows it focused.
      for (var i = 0; i < _kFocusTries; i++) {
        item = _itemFor(
          readScreen(),
          node: item.nodeId,
          label: null,
          index: null,
        );
        if (item.actions.contains(wanted.name)) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    }
    if (item.states.contains('disabled')) {
      throw StateError('$name is disabled now');
    }
    // Focus and showOnScreen are left out of what the screen lists, as
    // every focusable or scrollable node has them.
    final quiet =
        wanted == SemanticsAction.focus ||
        wanted == SemanticsAction.showOnScreen;
    if (!quiet && !item.actions.contains(wanted.name)) {
      throw StateError(
        '$name does not take ${wanted.name}; it takes '
        '${item.actions.isEmpty ? 'nothing' : item.actions.join(', ')}',
      );
    }
    if (controller.isPersonOnlyAt(item.rect.center, viewId: item.viewId)) {
      throw StateError('$name is the person\'s to press, not an agent\'s');
    }
    final owner = [
      for (final view in RendererBinding.instance.renderViews)
        if (view.flutterView.viewId == item.viewId) view.owner?.semanticsOwner,
    ].nonNulls.firstOrNull;
    if (owner == null) throw StateError('$name is no longer on screen');
    owner.performAction(
      item.nodeId,
      wanted,
      wanted == SemanticsAction.setText ? text : null,
    );
    await _drawn();
    return '${wanted.name} $name';
  }

  /// What [act] can do: what a screen reader does to a control, nothing
  /// that only an editor's menus do.
  static const _kActs = [
    SemanticsAction.tap,
    SemanticsAction.longPress,
    SemanticsAction.setText,
    SemanticsAction.focus,
    SemanticsAction.showOnScreen,
    SemanticsAction.increase,
    SemanticsAction.decrease,
    SemanticsAction.scrollUp,
    SemanticsAction.scrollDown,
    SemanticsAction.scrollLeft,
    SemanticsAction.scrollRight,
    SemanticsAction.dismiss,
  ];

  static KeyScreenItem _itemFor(
    List<KeyScreenItem> items, {
    required int? node,
    required String? label,
    required int? index,
  }) {
    if (node != null) {
      return items.where((item) => item.nodeId == node).firstOrNull ??
          (throw ArgumentError.value(
            node,
            'node',
            'not on screen; read screen',
          ));
    }
    if (label == null || label.isEmpty) {
      throw ArgumentError('Give a node from screen, or a label');
    }
    final exact = [
      for (final item in items)
        if (item.label == label) item,
    ];
    final lower = label.toLowerCase();
    final matches = exact.isNotEmpty
        ? exact
        : [
            for (final item in items)
              if (item.label.toLowerCase().contains(lower)) item,
          ];
    if (index != null) {
      if (index < 0 || index >= matches.length) {
        throw StateError(
          '"$label" matches ${matches.length} things, so there is no '
          '[$index]',
        );
      }
      return matches[index];
    }
    if (matches.length == 1) return matches.single;
    if (matches.isEmpty) {
      throw StateError('Nothing on screen is called "$label"; read screen');
    }
    final some = matches.take(8).map((item) => '"${item.label}"').join(', ');
    throw StateError(
      '"$label" matches ${matches.length} things ($some): give index or node',
    );
  }

  /// Completes once two frames have been drawn, so what an action started
  /// (a dialog opening, a page sliding in) has begun when the agent next
  /// reads the screen. Gives up waiting after [_kDrawnWait], so a call never
  /// hangs on an engine that draws nothing.
  static Future<void> _drawn() async {
    final done = Completer<void>();
    final giveUp = Timer(_kDrawnWait, () {
      if (!done.isCompleted) done.complete();
    });
    Future<void> frames() async {
      for (var i = 0; i < 2 && !done.isCompleted; i++) {
        SchedulerBinding.instance.scheduleForcedFrame();
        await SchedulerBinding.instance.endOfFrame;
      }
      if (!done.isCompleted) done.complete();
    }

    unawaited(frames());
    await done.future;
    giveUp.cancel();
  }

  /// How many times [act] reads a text field it tapped before it gives up
  /// waiting for the field to take text, 20 ms apart.
  static const _kFocusTries = 50;

  /// How long [_drawn] waits for its frames at most.
  static const _kDrawnWait = Duration(milliseconds: 200);

  /// Runs a command, as an agent; see [KeyFlowController.run].
  Future<Object?> run(String id, Object? args) async {
    final result = await controller.run(
      id,
      input: args == null ? null : _args(args),
      byAgent: true,
    );
    await _drawn();
    return result;
  }

  /// Runs a tool; see [KeyFlowController.runTool].
  Future<Object?> runTool(String name, Object? args) async {
    final result = await controller.runTool(
      name,
      args == null ? null : _args(args),
    );
    await _drawn();
    return result;
  }

  /// Plays a script given as an object or JSON text, and says how it ended.
  Future<String> play(Object? script) async {
    final parsed = switch (script) {
      String() => KeyScript.parse(script),
      Map() => KeyScript.fromJson(_map(script, 'a script')),
      _ => throw FormatException('Expected a script', script),
    };
    final end = await controller.play(parsed, byAgent: true);
    return end.name;
  }

  /// Stops a playing script.
  void stop() => controller.stopPlaying();

  /// Starts a recording; see [KeyFlowController.startRecording].
  void record() => controller.startRecording();

  /// Adds a caption to the recording running.
  void note(String text) {
    final recording = controller.recording;
    if (recording == null) throw StateError('No recording is running');
    recording.note(text);
  }

  /// The recording running, as plain data, or null.
  Map<String, Object?>? recording() => controller.recording?.toJson();

  /// Stops the recording and returns it as plain data.
  Map<String, Object?> stopRecording() {
    return controller.stopRecording().toJson();
  }

  static Map<String, Object?> _args(Object? args) {
    return switch (args) {
      null => const {},
      String() => _map(jsonDecode(args), 'args'),
      Map() => _map(args, 'args'),
      _ => throw FormatException('Expected args as an object', args),
    };
  }

  static Map<String, Object?> _map(Object? value, String what) {
    if (value is! Map) throw FormatException('Expected $what as an object');
    return {for (final MapEntry(:key, :value) in value.entries) '$key': value};
  }
}

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// One call a [KeyFlowBridge] takes, for its help.
@immutable
final class KeyBridgeCall {
  /// Its name: the method on `window` (web) or the path (local).
  final String name;

  /// Its arguments as help shows them (`id, args?`), or empty.
  final String params;

  /// What it does.
  final String description;

  /// Whether the web bridge offers it. A browser agent has screenshots and
  /// the page of its own.
  final bool onWeb;

  const KeyBridgeCall(
    this.name,
    this.params,
    this.description, {
    this.onWeb = true,
  });
}
