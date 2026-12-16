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
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:key_flow/key_flow.dart';

import '../helpers.dart';

void main() {
  late List<String> log;
  late KeyFlowController controller;
  late TextEditingController name;
  late TextEditingController other;
  late ScrollController scroll;
  late GlobalKey<NavigatorState> navigator;

  setUp(() {
    log = [];
    controller = KeyFlowController();
    name = TextEditingController();
    other = TextEditingController();
    scroll = ScrollController();
    navigator = GlobalKey<NavigatorState>();
  });
  tearDown(resetHardwareKeyboard);

  Widget button(String id, {bool enabled = true}) {
    return ElevatedButton(
      onPressed: enabled ? () => log.add(id) : null,
      onLongPress: enabled ? () => log.add('$id held') : null,
      child: Text(id),
    );
  }

  Widget anchored(String id, {bool enabled = true}) => KeyAnchor(
    id: id,
    child: button(id, enabled: enabled),
  );

  Widget field(String id, TextEditingController text) {
    return KeyAnchor(
      id: id,
      child: SizedBox(width: 300, child: TextField(controller: text)),
    );
  }

  /// [over] is drawn over the whole app, as a tour's layer is.
  Widget app({Widget? over, Widget? body}) {
    return MaterialApp(
      navigatorKey: navigator,
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.f3): VoidCallbackIntent(
          () => log.add('app shortcut'),
        ),
      },
      builder: (context, child) => KeyFlow(
        controller: controller,
        commands: [
          KeyCommand(
            id: 'save',
            label: 'Save',
            keys: const ['meta+s'],
            onRun: (_) => log.add('save'),
          ),
        ],
        child: Stack(children: [child!, ?over]),
      ),
      home: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.f2): () =>
              log.add('page shortcut'),
        },
        child: Scaffold(
          body:
              body ??
              ListView(
                controller: scroll,
                children: [
                  Wrap(
                    children: [
                      anchored('add'),
                      anchored('edit'),
                      anchored('off', enabled: false),
                      KeyFreezeExempt(child: button('skip')),
                    ],
                  ),
                  field('name', name),
                  field('other', other),
                  MouseRegion(
                    onEnter: (_) => log.add('enter'),
                    onExit: (_) => log.add('exit'),
                    child: const KeyAnchor(
                      id: 'hover',
                      child: SizedBox(width: 100, height: 40),
                    ),
                  ),
                  const SizedBox(height: 2000),
                ],
              ),
        ),
      ),
    );
  }

  Finder at(String text) => find.widgetWithText(ElevatedButton, text);

  Future<void> tap(WidgetTester tester, String text) =>
      tester.tap(at(text), warnIfMissed: false);

  Future<void> pressSave(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  }

  Finder fieldAt(String id) => find.descendant(
    of: find.byWidgetPredicate((w) => w is KeyAnchor && w.id == id),
    matching: find.byType(TextField),
  );

  group('pointers', () {
    testWidgets('reach only the excepted spot and exempt widgets', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      final freeze = controller.freeze(
        except: {'add'},
        onRefused: () => log.add('refused'),
      );
      await tap(tester, 'edit');
      expect(log, ['refused']);
      await tap(tester, 'add');
      await tap(tester, 'skip');
      expect(log, ['refused', 'add', 'skip']);
      freeze.release();
      await tap(tester, 'edit');
      expect(log.last, 'edit');
    });

    testWidgets('a press that starts on the spot is delivered whole', (
      tester,
    ) async {
      final events = <PointerEvent>[];
      await tester.pumpWidget(
        app(
          body: Align(
            alignment: Alignment.topLeft,
            child: KeyAnchor(
              id: 'pad',
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: events.add,
                onPointerMove: events.add,
                onPointerUp: events.add,
                child: const SizedBox(width: 50, height: 50),
              ),
            ),
          ),
        ),
      );
      final freeze = controller.freeze(except: {'pad'});
      final gesture = await tester.startGesture(const Offset(20, 20));
      await gesture.moveTo(const Offset(300, 300));
      // Moving on to the next place cuts off no press.
      freeze.except = {};
      await gesture.moveTo(const Offset(320, 300));
      await gesture.up();
      expect(events, [
        isA<PointerDownEvent>(),
        isA<PointerMoveEvent>(),
        isA<PointerMoveEvent>(),
        isA<PointerUpEvent>(),
      ]);

      // One that starts outside never gets in.
      freeze.except = {'pad'};
      events.clear();
      final outside = await tester.startGesture(const Offset(300, 300));
      await outside.moveTo(const Offset(20, 20));
      await outside.up();
      expect(events, isEmpty);
    });

    testWidgets('drags, the wheel and a trackpad do not scroll the rest', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      final freeze = controller.freeze(except: {'add'});
      const point = Offset(400, 400);
      Future<void> scrollAll() async {
        await tester.dragFrom(point, const Offset(0, -100));
        await tester.sendEventToBinding(
          const PointerScrollEvent(position: point, scrollDelta: Offset(0, 50)),
        );
        await tester.trackpadFling(
          find.byType(ListView),
          const Offset(0, -100),
          500,
          warnIfMissed: false,
        );
        await tester.pumpAndSettle();
      }

      await scrollAll();
      expect(scroll.offset, 0);
      freeze.release();
      await scrollAll();
      expect(scroll.offset, greaterThan(100));
    });

    testWidgets('hover only the spot, and a resting mouse stops hovering', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      final center = controller.findSpot('hover').rect.center;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: center);
      await tester.pump();
      expect(log, ['enter']);

      final freeze = controller.freeze(except: {'add'});
      await tester.pump();
      expect(log, ['enter', 'exit']);
      await mouse.moveTo(center + const Offset(3, 0));
      await tester.pump();
      expect(log, ['enter', 'exit']);

      freeze.except = {'hover'};
      await tester.pump();
      expect(log, ['enter', 'exit', 'enter']);
      await mouse.removePointer();
    });

    testWidgets('onPress tells the spot and how long it was held', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      final presses = <(String, int)>[];
      controller.freeze(
        except: {'add'},
        onPress: (spot, held) => presses.add((spot.id, held.inMilliseconds)),
      );
      Future<void> press({required int ms, Offset? endAt}) async {
        final center = tester.getCenter(at('add'));
        final gesture = await tester.createGesture();
        await gesture.down(center, timeStamp: const Duration(seconds: 1));
        if (endAt != null) await gesture.moveTo(endAt);
        await gesture.up(timeStamp: Duration(milliseconds: 1000 + ms));
      }

      await press(ms: 80);
      await press(ms: 600);
      expect(presses, [('add', 80), ('add', 600)]);

      // Not one that ends elsewhere, is cancelled, or is on an exempt widget.
      await press(ms: 80, endAt: const Offset(400, 400));
      final cancelled = await tester.startGesture(tester.getCenter(at('add')));
      await cancelled.cancel();
      await tap(tester, 'skip');
      expect(presses, hasLength(2));
    });
  });

  group('the spot', () {
    testWidgets('is found where it is now', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {'add'});
      final before = tester.getCenter(at('add'));
      scroll.jumpTo(10);
      await tester.pump();
      expect(tester.getCenter(at('add')), isNot(before));
      await tap(tester, 'add');
      expect(log, ['add']);
    });

    testWidgets('may be on a route or sheet that opens later', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {'add', 'in-sheet'});
      showModalBottomSheet<void>(
        context: navigator.currentContext!,
        builder: (context) =>
            Wrap(children: [anchored('in-sheet'), anchored('beside')]),
      ).ignore();
      await tester.pumpAndSettle();
      await tap(tester, 'beside');
      // On the route below now, under the sheet's barrier.
      await tap(tester, 'add');
      await tester.pumpAndSettle();
      expect(log, isEmpty);
      expect(at('in-sheet'), findsOneWidget);
      await tap(tester, 'in-sheet');
      expect(log, ['in-sheet']);
    });

    testWidgets('not on screen lets nothing through', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(
        except: {'missing'},
        onRefused: () => log.add('refused'),
      );
      await tap(tester, 'add');
      expect(log, ['refused']);
    });

    testWidgets('covered by something else takes no press', (tester) async {
      await tester.pumpWidget(
        app(
          over: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => log.add('cover'),
            child: const SizedBox.expand(),
          ),
        ),
      );
      controller.freeze(except: {'add'}, onRefused: () => log.add('refused'));
      await tap(tester, 'add');
      expect(log, ['refused']);
    });

    testWidgets('a place naming several lets each through, [n] one', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          body: Column(
            children: [
              for (final row in ['a', 'b'])
                KeyAnchor(
                  id: row,
                  child: KeyAnchor(id: 'tick', child: button('tick $row')),
                ),
            ],
          ),
        ),
      );
      final freeze = controller.freeze(except: {'tick'});
      Future<void> tapBoth() async {
        log.clear();
        await tap(tester, 'tick a');
        await tap(tester, 'tick b');
      }

      await tapBoth();
      expect(log, ['tick a', 'tick b']);
      freeze.except = {'b/tick'};
      await tapBoth();
      expect(log, ['tick b']);
      freeze.except = {'tick[0]'};
      await tapBoth();
      expect(log, ['tick a']);
    });

    testWidgets('of a press is the innermost excepted one', (tester) async {
      await tester.pumpWidget(
        app(
          body: KeyAnchor(id: 'row', child: anchored('tick')),
        ),
      );
      controller.freeze(
        except: {'tick', 'row'},
        onPress: (spot, _) => log.add(spot.place),
      );
      await tap(tester, 'tick');
      expect(log, ['row/tick', 'tick']);
    });
  });

  group('keys', () {
    testWidgets('run no shortcut, wherever it is set up', (tester) async {
      await tester.pumpWidget(app());
      Future<void> pressAll() async {
        await tester.sendKeyEvent(LogicalKeyboardKey.f2);
        await tester.sendKeyEvent(LogicalKeyboardKey.f3);
        await pressSave(tester);
      }

      await tester.tap(fieldAt('name'));
      await tester.pump();
      await pressAll();
      expect(log, ['page shortcut', 'app shortcut', 'save']);
      log.clear();

      // Neither from inside the spot, nor with the focus outside it.
      final freeze = controller.freeze(except: {'name'});
      await pressAll();
      freeze.except = {'add'};
      await pressAll();
      expect(log, isEmpty);

      freeze.release();
      await tester.tap(fieldAt('name'));
      await tester.pump();
      await pressAll();
      expect(log, hasLength(3));
    });

    testWidgets('a field in the spot still types and edits', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {'name'});
      await tester.tap(fieldAt('name'));
      await tester.pump();
      tester.testTextInput.enterText('Milk');
      await tester.pump();
      // Left to the platform, which types the letter.
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.keyA), isFalse);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.backspace), isTrue);
      expect(name.text, 'Mil');
    });

    testWidgets('a field outside loses the focus and cannot get it', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      bool isFocused(String id) {
        final editable = tester.widget<EditableText>(
          find.descendant(of: fieldAt(id), matching: find.byType(EditableText)),
        );
        return editable.focusNode.hasFocus;
      }

      await tester.tap(fieldAt('other'));
      await tester.pump();
      expect(isFocused('other'), isTrue);
      final freeze = controller.freeze(except: {'name'});
      await tester.pump();
      expect(isFocused('other'), isFalse);

      await tester.tap(fieldAt('name'));
      await tester.pump();
      expect(isFocused('name'), isTrue);
      // A press held back is no "tap outside" to the field in use.
      await tester.tapAt(const Offset(400, 400));
      await tester.pump();
      expect(isFocused('name'), isTrue);

      freeze.except = {'add'};
      await tester.pump();
      expect(isFocused('name'), isFalse);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('Tab goes round the free places, F6 nowhere', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {'edit'});
      Future<void> pressed() async {
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await pressed();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await pressed();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await pressed();
      expect(log, ['edit', 'skip', 'edit']);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await pressed();
      expect(log.last, 'skip');

      await tester.sendKeyEvent(LogicalKeyboardKey.f6);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await pressed();
      expect(log.last, 'skip');
      expect(log, hasLength(5));
    });

    testWidgets('an open panel closes and no key opens one', (tester) async {
      await tester.pumpWidget(app());
      controller.showPalette();
      await tester.pump();
      controller.freeze(except: {'add'});
      await tester.pump();
      expect(controller.panel, KeyFlowPanel.none);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      expect(controller.panel, KeyFlowPanel.none);
    });
  });

  group('a screen reader', () {
    void act(WidgetTester tester, String label, SemanticsAction action) {
      tester.binding.platformDispatcher.onSemanticsActionEvent!(
        ui.SemanticsActionEvent(
          type: action,
          nodeId: tester.getSemantics(at(label)).id,
          viewId: tester.view.viewId,
        ),
      );
    }

    testWidgets('acts only on the free places', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(app());
      final freeze = controller.freeze(
        except: {'add'},
        onRefused: () => log.add('refused'),
        onPress: (spot, held) => log.add('${spot.id} ${held.inMilliseconds}'),
      );
      act(tester, 'edit', SemanticsAction.tap);
      expect(log, ['refused']);
      log.clear();
      act(tester, 'add', SemanticsAction.tap);
      act(tester, 'add', SemanticsAction.longPress);
      act(tester, 'skip', SemanticsAction.tap);
      expect(log, ['add', 'add 0', 'add held', 'add 500', 'skip']);

      // Reading is not acting.
      log.clear();
      act(tester, 'edit', SemanticsAction.didGainAccessibilityFocus);
      expect(log, isEmpty);

      freeze.release();
      act(tester, 'edit', SemanticsAction.tap);
      expect(log, ['edit']);
      semantics.dispose();
    });
  });

  group('a script', () {
    KeyScript script(
      List<KeyStep> steps, {
      KeyCursorKind kind = KeyCursorKind.touch,
    }) {
      return KeyScript(
        steps: steps,
        cursors: [KeyCursor(id: 'me', kind: kind)],
        speed: 4,
      );
    }

    /// The person taps at [point], through the platform.
    void personTaps(WidgetTester tester, Offset point) {
      final ratio = tester.view.devicePixelRatio;
      ui.PointerData data(ui.PointerChange change) {
        return ui.PointerData(
          viewId: tester.view.viewId,
          change: change,
          device: 7,
          pointerIdentifier: 7,
          physicalX: point.dx * ratio,
          physicalY: point.dy * ratio,
          buttons: change == ui.PointerChange.down ? kPrimaryButton : 0,
        );
      }

      tester.binding.platformDispatcher.onPointerDataPacket!(
        ui.PointerDataPacket(
          data: [
            data(ui.PointerChange.add),
            data(ui.PointerChange.down),
            data(ui.PointerChange.up),
            data(ui.PointerChange.remove),
          ],
        ),
      );
    }

    testWidgets('presses, types and runs anything', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(
        except: {'add'},
        onRefused: () => log.add('refused'),
        onPress: (_, _) => log.add('press'),
      );
      await playAll(
        tester,
        controller,
        script(const [
          KeyStep.tap('edit'),
          KeyStep.tap('add'),
          KeyStep.type('Eggs', at: 'other'),
          KeyStep.keys('meta+s'),
        ]),
      );
      expect(log, ['edit', 'add', 'save']);
      expect(other.text, 'Eggs');
      // The field is out of the person's reach again.
      await tester.pump();
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('hovers anything with its mouse', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {});
      await playAll(
        tester,
        controller,
        script(const [KeyStep.point('hover')], kind: KeyCursorKind.mouse),
      );
      expect(log, ['enter', 'exit']);
    });

    testWidgets('plays on when the person presses, and Skip works', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {});
      Future<KeyPlayEnd> playPressing(
        String text, {
        KeyPersonPress? personPress,
      }) {
        return playAll(
          tester,
          controller,
          script(const [KeyStep.wait(Duration(seconds: 2))]),
          personPress: personPress,
          meanwhile: () async => personTaps(tester, tester.getCenter(at(text))),
        );
      }

      expect(await playPressing('edit'), KeyPlayEnd.finished);
      expect(log, isEmpty);
      expect(await playPressing('skip'), KeyPlayEnd.finished);
      expect(log, ['skip']);
      expect(
        await playPressing('edit', personPress: KeyPersonPress.stops),
        KeyPlayEnd.stopped,
      );
      expect(log, ['skip']);
    });

    testWidgets('Escape stops it only when the caller said so', (tester) async {
      await tester.pumpWidget(app());
      controller.freeze(except: {});
      Future<KeyPlayEnd> playEscaping(KeyPersonPress? personPress) {
        return playAll(
          tester,
          controller,
          script(const [KeyStep.wait(Duration(seconds: 2))]),
          personPress: personPress,
          meanwhile: () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
        );
      }

      expect(await playEscaping(null), KeyPlayEnd.finished);
      expect(await playEscaping(KeyPersonPress.stops), KeyPlayEnd.stopped);
    });
  });

  group('press', () {
    testWidgets('presses a place at once, with no cursor', (tester) async {
      await tester.pumpWidget(app());
      await controller.press('add');
      expect(log, ['add']);
      expect(controller.isPlaying, isFalse);
    });

    testWidgets('holds for a long press', (tester) async {
      await tester.pumpWidget(app());
      var done = false;
      controller
          .press('add', hold: const Duration(milliseconds: 600))
          .then((_) => done = true)
          .ignore();
      await tester.pump(const Duration(milliseconds: 550));
      expect(log, ['add held']);
      expect(done, isFalse);
      await tester.pump(const Duration(milliseconds: 100));
      expect(log, ['add held']);
      expect(done, isTrue);
    });

    testWidgets('works while frozen, through an exempt layer over the place', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          over: KeyFreezeExempt(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => log.add('layer'),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      await expectLater(controller.press('add'), throwsStateError);

      controller.freeze(except: {'add'}, onPress: (_, _) => log.add('press'));
      await tap(tester, 'add');
      expect(log, ['layer']);
      await controller.press('add');
      await controller.press('edit');
      expect(log, ['layer', 'add', 'edit']);
    });

    testWidgets('fails on a place missing, covered or disabled', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      await expectLater(controller.press('missing'), throwsStateError);
      await expectLater(controller.press('off'), throwsStateError);
      showDialog<void>(
        context: navigator.currentContext!,
        builder: (_) => const AlertDialog(),
      ).ignore();
      await tester.pumpAndSettle();
      await expectLater(controller.press('add'), throwsStateError);
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      scroll.jumpTo(60);
      await tester.pump();
      await expectLater(controller.press('add'), throwsStateError);
      expect(log, isEmpty);
    });

    testWidgets('fails while a script plays', (tester) async {
      await tester.pumpWidget(app());
      await playAll(
        tester,
        controller,
        const KeyScript(steps: [KeyStep.wait(Duration(seconds: 1))]),
        meanwhile: () => expectLater(controller.press('add'), throwsStateError),
      );
      expect(log, isEmpty);
    });

    testWidgets('lets go without a tap if the KeyFlow goes meanwhile', (
      tester,
    ) async {
      await tester.pumpWidget(app());
      final pressing = controller.press(
        'add',
        hold: const Duration(milliseconds: 100),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
      await pressing;
      expect(log, isEmpty);
    });
  });

  group('a freeze', () {
    testWidgets('moves on to other places without releasing', (tester) async {
      await tester.pumpWidget(app());
      final freeze = controller.freeze(except: {'add'});
      freeze.except = {'edit'};
      expect(freeze.except, {'edit'});
      await tap(tester, 'add');
      await tap(tester, 'edit');
      expect(log, ['edit']);
      expect(() => freeze.except = {'a//b'}, throwsFormatException);
      expect(freeze.except, {'edit'});
    });

    testWidgets('is released once, and then another can start', (tester) async {
      await tester.pumpWidget(app());
      final first = controller.freeze(except: {'add'});
      expect(() => controller.freeze(except: {}), throwsStateError);
      expect(first.isReleased, isFalse);
      first.release();
      expect(first.isReleased, isTrue);
      final second = controller.freeze(except: {'edit'});
      first.release();
      first.except = {'add'};
      await tap(tester, 'add');
      await tap(tester, 'edit');
      expect(log, ['edit']);
      second.release();
    });

    testWidgets('goes with its KeyFlow, leaving nothing behind', (
      tester,
    ) async {
      final dispatcher = tester.binding.platformDispatcher;
      final semanticsHandler = dispatcher.onSemanticsActionEvent;
      await tester.pumpWidget(app());
      final freeze = controller.freeze(except: {});
      expect(dispatcher.onSemanticsActionEvent, isNot(semanticsHandler));
      await tester.pumpWidget(const SizedBox());
      expect(freeze.isReleased, isTrue);
      expect(dispatcher.onSemanticsActionEvent, semanticsHandler);

      await tester.pumpWidget(app());
      await tap(tester, 'edit');
      await pressSave(tester);
      expect(log, ['edit', 'save']);
    });

    testWidgets('holds back the native menus', (tester) async {
      await withPlatformAsync(TargetPlatform.macOS, () async {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => KeyFlow(
              controller: controller,
              commands: [
                KeyGroup(
                  id: 'file',
                  label: 'File',
                  inMenuBar: true,
                  children: [
                    KeyCommand(
                      id: 'save',
                      label: 'Save',
                      onRun: (_) => log.add('save'),
                    ),
                  ],
                ),
              ],
              child: KeyFlowMenuBar(child: child!),
            ),
            home: const SizedBox(),
          ),
        );
        final bar = tester.widget<PlatformMenuBar>(
          find.byType(PlatformMenuBar),
        );
        final file = bar.menus.last as PlatformMenu;
        final save = file.menus.single;
        final freeze = controller.freeze(
          except: {},
          onRefused: () => log.add('refused'),
        );
        save.onSelected!();
        freeze.release();
        save.onSelected!();
        expect(log, ['refused', 'save']);
      });
    });

    test('needs a KeyFlow', () {
      expect(() => controller.freeze(except: {}), throwsStateError);
    });
  });

  testWidgets('an exempt widget outside a KeyFlow is just its child', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: KeyFreezeExempt(child: button('skip'))),
    );
    await tap(tester, 'skip');
    expect(log, ['skip']);
  });
}
