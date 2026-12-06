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

import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:key_flow/key_flow.dart';

/// A call to the local bridge: status, then the decoded JSON body (or the
/// raw bytes for a PNG).
typedef Answer = ({int status, Object? body, ContentType? type});

Future<Answer> post(
  String url,
  String call, {
  String? token,
  Object? args,
  String method = 'POST',
  String? host,
}) async {
  final client = HttpClient();
  try {
    final request = await client.openUrl(method, Uri.parse('$url/$call'));
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    if (host != null) request.headers.host = host;
    if (args != null) request.write(jsonEncode(args));
    final response = await request.close();
    final bytes = await response.fold<List<int>>(
      [],
      (all, chunk) => all..addAll(chunk),
    );
    final type = response.headers.contentType;
    final body = type?.mimeType == 'application/json'
        ? jsonDecode(utf8.decode(bytes))
        : bytes;
    return (status: response.statusCode, body: body, type: type);
  } finally {
    client.close(force: true);
  }
}

void main() {
  // flutter_test answers every HttpClient request with 400 unless told
  // otherwise; these calls go to a real server.
  setUp(() => HttpOverrides.global = null);

  late Directory directory;
  setUp(
    () => directory = Directory.systemTemp.createTempSync('key_flow_bridge'),
  );
  tearDown(() => directory.deleteSync(recursive: true));

  var added = 0;
  setUp(() => added = 0);

  Widget app({String? localBridge = 'test-app', bool isLocked = true}) {
    return MaterialApp(
      builder: (context, child) => KeyFlow(
        localBridge: localBridge,
        localBridgeDirectory: directory.path,
        commands: [
          KeyCommand(
            id: 'add',
            label: 'Add one',
            keys: const ['meta+n'],
            onRun: (_) => added++,
          ),
          KeyCommand(
            id: 'say',
            label: 'Say something',
            params: const [KeyParam(name: 'text', description: 'What to say')],
            onRunWithArgs: (_, args) => added += args.string('text').length,
          ),
          KeyCommand(
            id: 'locked',
            label: 'Locked',
            enabled: !isLocked,
            onRun: (_) {},
          ),
        ],
        child: child!,
      ),
      home: Scaffold(
        body: Column(
          children: [
            const Text('Hello there'),
            KeyAnchor(
              id: 'add-button',
              label: 'Add',
              child: ElevatedButton(
                onPressed: () => added++,
                child: const Text('Add'),
              ),
            ),
            const ElevatedButton(onPressed: null, child: Text('Nope')),
            Checkbox(value: true, onChanged: (_) {}),
            IconButton(
              tooltip: 'Play',
              onPressed: () {},
              icon: const Icon(Icons.play_arrow),
            ),
            const SizedBox(
              width: 200,
              child: TextField(decoration: InputDecoration(labelText: 'Name')),
            ),
            KeyPersonOnly(
              child: ElevatedButton(
                onPressed: () => added += 100,
                child: const Text('Allow'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds [widget] with real I/O allowed, so the bridge it opens or closes
  /// can reach the disk and the network: a test's fake-async zone holds
  /// real I/O back.
  Future<void> mount(WidgetTester tester, Widget widget) async {
    await tester.runAsync(() => tester.pumpWidget(widget));
  }

  /// Lets real time pass, and the callbacks it brings run: the bridge starts
  /// and stops from inside the test's fake-async zone.
  Future<void> settle(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }

  /// Waits, with real time, for the bridge file to show (the server starts
  /// asynchronously), then reads it.
  Future<Map<String, Object?>> bridgeFile(WidgetTester tester) async {
    final file = File('${directory.path}/test-app.json');
    for (var i = 0; i < 100 && !file.existsSync(); i++) {
      await settle(tester);
    }
    expect(
      file.existsSync(),
      isTrue,
      reason: 'the bridge file was not written',
    );
    return (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>();
  }

  /// Runs a bridge call with real I/O while frames keep coming (a
  /// screenshot waits for the end of a frame).
  Future<Answer> call(
    WidgetTester tester,
    Map<String, Object?> bridge,
    String name, {
    Object? args,
    bool withToken = true,
    String method = 'POST',
    String? host,
  }) async {
    Answer? answer;
    final pending = tester.runAsync(() async {
      answer = await post(
        bridge['url']! as String,
        name,
        token: withToken ? bridge['token']! as String : null,
        args: args,
        method: method,
        host: host,
      );
    });
    // Frames keep coming while the call is out: a screenshot or a played
    // script waits for them. One runAsync at a time, so only pumps here.
    for (var i = 0; i < 2000 && answer == null; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await pending;
    return answer!;
  }

  testWidgets('writes an owner-only file with the address, token and pid', (
    tester,
  ) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    expect(bridge['name'], 'test-app');
    expect(bridge['url'], startsWith('http://127.0.0.1:'));
    expect(bridge['token'], isA<String>());
    expect((bridge['token']! as String).length, greaterThanOrEqualTo(40));
    expect(bridge['pid'], pid);
    if (!Platform.isWindows) {
      final mode =
          File('${directory.path}/test-app.json').statSync().mode & 0x1FF;
      expect(mode, 0x180, reason: 'expected 600, got ${mode.toRadixString(8)}');
      final folderMode = directory.statSync().mode & 0x1FF;
      expect(
        folderMode,
        0x1C0,
        reason: 'expected 700, got ${folderMode.toRadixString(8)}',
      );
    }
    await mount(tester, const SizedBox());
  });

  testWidgets(
    'refuses calls without the token, from another host, or not POST',
    (tester) async {
      await mount(tester, app());
      final bridge = await bridgeFile(tester);
      expect(
        (await call(tester, bridge, 'commands', withToken: false)).status,
        401,
      );
      expect(
        (await call(tester, bridge, 'commands', host: 'evil.example')).status,
        403,
      );
      expect(
        (await call(tester, bridge, 'commands', method: 'GET')).status,
        405,
      );
      final unknown = await call(tester, bridge, 'nope');
      expect(unknown.status, 404);
      expect((unknown.body! as Map)['error'], contains('/help'));
      await mount(tester, const SizedBox());
    },
  );

  testWidgets('help, commands and tools describe what can run', (tester) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    final help = (await call(tester, bridge, 'help')).body! as Map;
    for (final name in KeyFlowBridge.calls.map((c) => c.name)) {
      expect(help['result'], contains('/$name'));
    }
    final commands =
        ((await call(tester, bridge, 'commands')).body! as Map)['result']!
            as List;
    final ids = commands.map((c) => (c as Map)['id']).toList();
    expect(ids, containsAll(['add', 'say', 'locked']));
    final tools =
        ((await call(tester, bridge, 'tools')).body! as Map)['result']! as List;
    expect(tools, isNotEmpty);
    await mount(tester, const SizedBox());
  });

  testWidgets(
    'run and runTool run commands; bad calls answer 400 and change nothing',
    (tester) async {
      await mount(tester, app());
      final bridge = await bridgeFile(tester);
      expect(
        (await call(tester, bridge, 'run', args: {'id': 'add'})).status,
        200,
      );
      expect(added, 1);
      final said = await call(
        tester,
        bridge,
        'run',
        args: {
          'id': 'say',
          'args': {'text': 'hey'},
        },
      );
      expect(said.status, 200, reason: '${said.body}');
      expect(added, 4);

      final missing = await call(
        tester,
        bridge,
        'run',
        args: {'id': 'nothing'},
      );
      expect(missing.status, 400);
      expect((missing.body! as Map)['error'], contains('nothing'));
      final locked = await call(tester, bridge, 'run', args: {'id': 'locked'});
      expect(locked.status, 400);
      expect((locked.body! as Map)['error'], contains('cannot run now'));
      final badArgs = await call(
        tester,
        bridge,
        'run',
        args: {
          'id': 'say',
          'args': {'text': 3},
        },
      );
      expect(badArgs.status, 400);
      final noId = await call(tester, bridge, 'run', args: {'what': 'add'});
      expect(noId.status, 400);
      expect(added, 4);
      await mount(tester, const SizedBox());
    },
  );

  testWidgets('spots list anchors; play and record go through the bridge', (
    tester,
  ) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    final spots =
        ((await call(tester, bridge, 'spots')).body! as Map)['result']! as List;
    expect(spots.map((s) => (s as Map)['place']), contains('add-button'));

    // Playing needs frames and real timers together, which a widget test
    // over real HTTP cannot give; the test below plays through the bridge
    // with pumped frames.
    expect((await call(tester, bridge, 'record')).status, 200);
    expect(
      (await call(tester, bridge, 'note', args: {'text': 'Say it'})).status,
      200,
    );
    expect(
      (await call(
        tester,
        bridge,
        'run',
        args: {
          'id': 'say',
          'args': {'text': 'hey'},
        },
      )).status,
      200,
    );
    expect(added, 3);
    final recording =
        ((await call(tester, bridge, 'recording')).body! as Map)['result']!
            as Map;
    expect(recording['script'], isA<Map<String, Object?>>());
    final stopped =
        ((await call(tester, bridge, 'stopRecording')).body! as Map)['result']!
            as Map;
    final steps = (stopped['script']! as Map)['steps']! as List;
    expect(steps.map((s) => (s as Map)['do']), containsAll(['caption', 'run']));
    final noRecording = await call(tester, bridge, 'note', args: {'text': 'x'});
    expect(noRecording.status, 400);
    expect((noRecording.body! as Map)['error'], contains('No recording'));
    final badScript = await call(tester, bridge, 'play', args: {'script': 3});
    expect(badScript.status, 400);
    await mount(tester, const SizedBox());
  });

  testWidgets('play takes a script as JSON and presses for real', (
    tester,
  ) async {
    await mount(tester, app(localBridge: null));
    final controller = KeyFlow.of(tester.element(find.text('Hello there')));
    final bridge = KeyFlowBridge(controller);
    String? end;
    final playing = bridge.play(
      '{"speed": 10, "steps": [{"do": "tap", "at": "add-button"}, '
      '{"do": "run", "command": "add"}]}',
    )..then((value) => end = value);
    for (var i = 0; i < 600 && end == null; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await playing;
    expect(end, 'finished');
    expect(added, 2);
  });

  testWidgets('screen reads text, roles, states and actions from semantics', (
    tester,
  ) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    await tester.pump();
    final items =
        (((await call(tester, bridge, 'screen')).body! as Map)['result']!
                as List)
            .cast<Map<String, Object?>>();
    Map<String, Object?> item(String label) => items.firstWhere(
      (i) => i['label'] == label,
      orElse: () => fail('No "$label" in $items'),
    );
    expect(item('Hello there')['roles'], isNull);
    expect(item('Add')['roles'], contains('button'));
    expect(item('Add')['actions'], contains('tap'));
    expect(item('Nope')['states'], contains('disabled'));
    expect(
      items.any((i) => ((i['states'] as List?) ?? []).contains('checked')),
      isTrue,
    );
    expect(
      items.any((i) => ((i['roles'] as List?) ?? []).contains('textField')),
      isTrue,
    );
    // An icon button's tooltip and inner node repeat it: listed once.
    final plays = items.where(
      (i) => i['label'] == 'Play' || i['tooltip'] == 'Play',
    );
    expect(plays, hasLength(1), reason: '$plays');
    expect(plays.single['roles'], contains('button'));
    final rect = item('Add')['rect']! as List;
    expect(rect, hasLength(4));
    expect((rect[2] as num) > 0 && (rect[3] as num) > 0, isTrue);
    await mount(tester, const SizedBox());
  });

  testWidgets('act does what a screen reader does, never to the person\'s', (
    tester,
  ) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    await tester.pump();
    final tapped = await call(tester, bridge, 'act', args: {'label': 'Add'});
    expect(tapped.status, 200, reason: '${tapped.body}');
    expect(added, 1);

    final allow = await call(tester, bridge, 'act', args: {'label': 'Allow'});
    expect(allow.status, 400);
    expect((allow.body! as Map)['error'], contains('person'));
    final disabled = await call(tester, bridge, 'act', args: {'label': 'Nope'});
    expect(disabled.status, 400);
    final badAction = await call(
      tester,
      bridge,
      'act',
      args: {'label': 'Add', 'action': 'copy'},
    );
    expect(badAction.status, 400);
    final nothing = await call(
      tester,
      bridge,
      'act',
      args: {'label': 'Nowhere'},
    );
    expect(nothing.status, 400);
    expect(added, 1);
    await mount(tester, const SizedBox());
  });

  testWidgets('screenshot answers with a PNG of the app', (tester) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    final shot = await call(tester, bridge, 'screenshot');
    expect(shot.status, 200);
    expect(shot.type?.mimeType, 'image/png');
    expect((shot.body! as List<int>).take(4), [0x89, 0x50, 0x4E, 0x47]);
    await mount(tester, const SizedBox());
  });

  testWidgets('the file goes and the port closes when the KeyFlow goes', (
    tester,
  ) async {
    await mount(tester, app());
    final bridge = await bridgeFile(tester);
    await mount(tester, const SizedBox());
    final file = File('${directory.path}/test-app.json');
    for (var i = 0; i < 100 && file.existsSync(); i++) {
      await settle(tester);
    }
    expect(file.existsSync(), isFalse);
    Object? failure;
    await tester.runAsync(() async {
      try {
        await post(
          bridge['url']! as String,
          'help',
          token: bridge['token']! as String,
        );
      } catch (error) {
        failure = error;
      }
    });
    expect(failure, isA<SocketException>());
  });

  testWidgets(
    'on macOS the bridge waits for the platform to turn semantics on',
    (tester) async {
      // Turning semantics on before macOS does desyncs its accessibility
      // tree, which can crash the engine: the bridge waits for the platform.
      await mount(tester, app());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      expect(File('${directory.path}/test-app.json').existsSync(), isFalse);
      expect(tester.binding.semanticsEnabled, isFalse);

      tester.binding.platformDispatcher.semanticsEnabledTestValue = true;
      final bridge = await bridgeFile(tester);
      expect(bridge['name'], 'test-app');
      final screen = await call(tester, bridge, 'screen');
      expect(screen.status, 200);
      await mount(tester, const SizedBox());
      // Closing lets the semantics go: wait until it has closed.
      final file = File('${directory.path}/test-app.json');
      for (var i = 0; i < 100 && file.existsSync(); i++) {
        await settle(tester);
      }
      expect(file.existsSync(), isFalse);
      // The framework holds a handle of its own while the platform's
      // semantics are on; let it go before the test's end checks.
      tester.binding.platformDispatcher.clearSemanticsEnabledTestValue();
    },
    // As on a Mac before the window says a screen reader started.
    semanticsEnabled: false,
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('no bridge, no file; a bad name is reported, not ignored', (
    tester,
  ) async {
    await mount(tester, app(localBridge: null));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    expect(directory.listSync(), isEmpty);

    await mount(tester, app(localBridge: 'no/slashes'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    expect(tester.takeException(), isA<ArgumentError>());
    expect(directory.listSync(), isEmpty);
    await mount(tester, const SizedBox());
  });

  test(
    'the web bridge offers what a browser agent lacks no screenshot for',
    () {
      final bridge = KeyFlowBridge(KeyFlowController());
      final web = bridge.webHelp('keyFlow');
      expect(web, contains('keyFlow.play(script)'));
      expect(web, isNot(contains('screenshot')));
      expect(web, isNot(contains('keyFlow.screen(')));
      final local = bridge.localHelp('http://127.0.0.1:1');
      expect(local, contains('POST http://127.0.0.1:1/screenshot'));
      expect(local, contains('POST http://127.0.0.1:1/run {id, args?}'));
    },
  );
}
