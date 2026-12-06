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

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:key_flow/key_flow.dart';

import '../helpers.dart';

void main() {
  late List<String> log;
  late KeyFlowController controller;
  late TextEditingController text;
  late TextEditingController note;

  setUp(() {
    log = [];
    controller = KeyFlowController();
    text = TextEditingController();
    note = TextEditingController();
  });
  tearDown(resetHardwareKeyboard);

  Widget app() {
    return MaterialApp(
      builder: (context, child) => KeyFlow(
        controller: controller,
        commands: [
          KeyCommand(
            id: 'approve',
            label: 'Approve',
            keys: const ['meta+shift+y'],
            hiddenFrom: const {KeySurface.agents},
            onRun: (_) => log.add('approve'),
          ),
          KeyCommand(
            id: 'save',
            label: 'Save',
            keys: const ['meta+s'],
            onRun: (_) => log.add('save'),
          ),
        ],
        child: child!,
      ),
      home: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KeyAnchor(
              id: 'open',
              child: ElevatedButton(
                onPressed: () => log.add('open'),
                child: const Text('Open'),
              ),
            ),
            SizedBox(
              width: 300,
              child: TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note'),
              ),
            ),
            KeyPersonOnly(
              child: Column(
                children: [
                  KeyAnchor(
                    id: 'allow',
                    child: ElevatedButton(
                      onPressed: () => log.add('allow'),
                      child: const Text('Allow'),
                    ),
                  ),
                  KeyAnchor(
                    id: 'answer',
                    child: SizedBox(
                      width: 300,
                      child: TextField(
                        controller: text,
                        decoration: const InputDecoration(labelText: 'Answer'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  KeyScript script(List<KeyStep> steps) {
    return KeyScript(
      steps: steps,
      cursors: const [KeyCursor(id: 'me', kind: KeyCursorKind.touch)],
      speed: 4,
    );
  }

  /// Plays [steps] as an agent; the error it fails with, or null.
  Future<Object?> playAsAgent(WidgetTester tester, List<KeyStep> steps) async {
    var done = false;
    Object? failure;
    controller
        .play(script(steps), byAgent: true)
        .then<void>(
          (_) => done = true,
          onError: (Object error) {
            failure = error;
            done = true;
          },
        );
    for (var i = 0; i < 3000 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(done, isTrue, reason: 'the script never ended');
    return failure;
  }

  Offset centerOf(WidgetTester tester, String label) {
    return tester.getCenter(find.widgetWithText(ElevatedButton, label));
  }

  testWidgets('knows where the person-only controls are', (tester) async {
    await tester.pumpWidget(app());
    final viewId = tester.view.viewId;
    expect(
      controller.isPersonOnlyAt(centerOf(tester, 'Allow'), viewId: viewId),
      isTrue,
    );
    expect(
      controller.isPersonOnlyAt(centerOf(tester, 'Open'), viewId: viewId),
      isFalse,
    );
    expect(KeyPersonOnly.contains(tester.element(find.text('Allow'))), isTrue);
    expect(KeyPersonOnly.contains(tester.element(find.text('Open'))), isFalse);
  });

  testWidgets('forgets a control once it leaves the screen', (tester) async {
    await tester.pumpWidget(app());
    final allow = centerOf(tester, 'Allow');
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            KeyFlow(controller: controller, commands: const [], child: child!),
        home: const Scaffold(body: SizedBox()),
      ),
    );
    expect(
      controller.isPersonOnlyAt(allow, viewId: tester.view.viewId),
      isFalse,
    );
  });

  testWidgets('an agent cannot run a command hidden from agents', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await expectLater(
      controller.run('approve', byAgent: true),
      throwsA(isA<StateError>()),
    );
    expect(log, isEmpty);
    await controller.run('save', byAgent: true);
    await controller.run('approve');
    expect(log, ['save', 'approve']);
  });

  testWidgets('an agent\'s script cannot tap a person-only control', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final failure = await playAsAgent(tester, [const KeyStep.tap('allow')]);
    expect(failure, isA<StateError>());
    expect(log, isEmpty);
    expect(await playAsAgent(tester, [const KeyStep.tap('open')]), isNull);
    expect(log, ['open']);
  });

  testWidgets('the person\'s own script still taps it', (tester) async {
    await tester.pumpWidget(app());
    await playAll(tester, controller, script([const KeyStep.tap('allow')]));
    expect(log, ['allow']);
  });

  testWidgets('an agent\'s script cannot type into a person-only field', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    final failure = await playAsAgent(tester, [
      const KeyStep.type('yes', at: 'answer'),
    ]);
    expect(failure, isA<StateError>());
    expect(text.text, isEmpty);
  });

  testWidgets('an agent\'s script cannot run or press a hidden command', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    expect(
      await playAsAgent(tester, [const KeyStep.run('approve')]),
      isA<StateError>(),
    );
    expect(
      await playAsAgent(tester, [const KeyStep.keys('meta+shift+y')]),
      isA<StateError>(),
    );
    expect(log, isEmpty);
    expect(await playAsAgent(tester, [const KeyStep.keys('meta+s')]), isNull);
    expect(log, ['save']);
  });

  /// Waits for [action] while frames come; the error it fails with, or null.
  Future<Object?> settled(WidgetTester tester, Future<Object?> action) async {
    var done = false;
    Object? failure;
    action.then<void>(
      (_) => done = true,
      onError: (Object error) {
        failure = error;
        done = true;
      },
    );
    for (var i = 0; i < 500 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(done, isTrue, reason: 'the action never ended');
    return failure;
  }

  testWidgets('the bridge\'s act fills a field, never a person-only one', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(app());
    final bridge = KeyFlowBridge(controller);
    expect(
      await settled(
        tester,
        bridge.act(label: 'Note', action: 'setText', text: 'Milk'),
      ),
      isNull,
    );
    expect(note.text, 'Milk');
    expect(
      await settled(
        tester,
        bridge.act(label: 'Answer', action: 'setText', text: 'yes'),
      ),
      isA<StateError>(),
    );
    expect(text.text, isEmpty);
    expect(
      await settled(tester, bridge.act(label: 'Allow')),
      isA<StateError>(),
    );
    expect(log, isEmpty);
    semantics.dispose();
  });
}
