[![pub](https://img.shields.io/pub/v/key_flow.svg)](https://pub.dev/packages/key_flow)
[![tag](https://img.shields.io/badge/Tag-v0.2.0-purple?logo=github)](https://github.com/dev-cetera/key_flow/tree/v0.2.0)
[![instagram](https://img.shields.io/badge/Instagram-E4405F?logo=instagram&logoColor=white)](https://www.instagram.com/dev_cetera/)
[![license](https://img.shields.io/badge/License-MIT-blue.svg)](https://raw.githubusercontent.com/dev-cetera/key_flow/main/LICENSE)

---

<!-- BEGIN _README_CONTENT -->

# key_flow

[![Pub Version](https://img.shields.io/pub/v/key_flow)](https://pub.dev/packages/key_flow)

Keyboard-first Flutter apps that screen readers and AI agents can use too.

Declare what your app can do once, as a tree of commands nested as deep as you like. key_flow turns it into:

- **Shortcuts**, including keys pressed one after another (`G P 1`). After the first key a panel shows what to press next, and it waits until you choose: no one has to be quick, an agent included.
- **A command palette** (⌘K), **a sheet of every shortcut** (`?` or ⌘/), **jump mode** (⌘J puts letters on every control; type them to press it) and **moving between areas** (F6). Nothing needs a mouse.
- **Menus**: the macOS menu bar, or a bar drawn in the window on Windows, Linux and the web.
- **Accessible controls**: anything linked to a command gets its name, keys, enabled and on/off state, and a focus ring.
- **Plain data for AI**: the commands in force as a list, or as tool definitions for a model with typed parameters, and a way to run them by id.
- **Shows how it's done**: a script moves one or more cursors over the app, presses its controls for real, types into its fields and shows the keys and captions, for tours, help, and videos for the web and social media. A browser agent can drive it too.

## Quick start

```dart
MaterialApp(
  builder: (context, child) => KeyFlow(
    commands: [
      KeyCommand(id: 'new', label: 'New project', keys: ['meta+n'],
          onRun: (context) => newProject()),
      KeyGroup(id: 'go', label: 'Go to', keys: ['g'], children: [
        KeyCommand(id: 'inbox', label: 'Inbox', keys: ['i'],
            onRun: (context) => openInbox()),
        KeyGroup(id: 'project', label: 'Project', keys: ['p'], children: [
          for (final (i, p) in projects.indexed)
            KeyCommand(id: p.id, label: p.name, keys: ['${i + 1}'],
                onRun: (context) => open(p)),
        ]),
      ]),
    ],
    child: KeyFlowMenuBar(drawOnOtherPlatforms: true, child: child!),
  ),
  home: const HomePage(),
);
```

Put `KeyFlow` in `MaterialApp.builder` (or `WidgetsApp.builder`) so it covers every route and dialog.

## Nesting

Two kinds of nesting work together.

**By where the person is.** Wrap each part of the screen that has commands of its own in a `KeyFlowScope`. The commands in force are the app's, then each scope's around the focused widget; the nearest wins when two use the same keys. A click inside a scope moves the focus into it.

```dart
Row(children: [
  KeyFlowScope(
    region: 'Sidebar',                       // F6 moves between named areas
    commands: [KeyCommand(id: 'next', label: 'Next', keys: ['down'], onRun: ...)],
    child: const ProjectList(),
  ),
  KeyFlowScope(
    region: 'Editor',
    commands: [
      KeyCommand(id: 'run', label: 'Run', keys: ['meta+r'], onRun: ...),
      KeyGroup(id: 'step', label: 'Step', keys: ['s'], children: [   // S, then:
        KeyCommand(id: 'add', label: 'Add step', keys: ['a'], onRun: ...),
        KeyCommand(id: 'delete', label: 'Delete step', keys: ['d'], onRun: ...),
      ]),
    ],
    child: const Editor(),
  ),
]);
```

**Inside the keys.** A `KeyGroup` with `keys` is a step: its children's keys come after its own (`G` then `P` then `1`). A group without keys only gathers commands under a name, for a menu, the palette or the shortcut sheet, and its children's keys work as if it were not there.

- Full ids join the groups' ids with dots: `go.project.shop`. Ids use letters, digits, `-` and `_` and are never translated.
- A group with the same id in an inner scope is the same group: the scope adds children to it and replaces those with the same id. A page can add itself to the app's "Go to" group by declaring `KeyGroup(id: 'go', children: [...])` with only its own children.
- `KeyDivider()` draws a line in menus and panels.
- Keys that could mean two things in the same scope are printed in debug builds; between scopes the nearer one deliberately wins.

## Writing keys

| Text | Means |
|---|---|
| `meta+k` | ⌘K on macOS and iOS, Ctrl+K elsewhere |
| `ctrl+k` | Ctrl+K everywhere |
| `alt+shift+enter`, `f5`, `escape`, `up`, `space`, `meta++` | as written |
| `g` | the G key alone (left to text fields while someone types) |
| `?`, `/` | whatever key types that character on the person's layout |
| `g p 1` | G, then P, then 1 |
| `⌘⇧K`, `G P 1` | what the panels show reads back the same |

`KeyBinding.parse` and `KeyActivator.parse` read them; `toSpec()` and `describe()` write them back.

## Linking controls

`KeyTarget` makes anything a control for a command: Tab reaches it, Enter or Space presses it, a click runs it, hovering shows its keys, and a screen reader or agent reads it by the command's name. It greys out when the command cannot run and shows on or off for a switch (`checked`).

```dart
KeyTarget(command: 'run', child: MyRunButtonLook())
```

For a control that is already a button, `KeyHint` adds the command's name, keys and tooltip, and `callbackFor` greys it out with the command:

```dart
KeyHint(
  command: 'run',
  child: IconButton(
    icon: const Icon(Icons.play_arrow),
    onPressed: KeyFlow.of(context).callbackFor(context, 'run'),
  ),
)
```

## Panels and how they look

key_flow adds a `keyflow` group with the palette (⌘K), the shortcut sheet (`?`, ⌘/), jump mode (⌘J) and moving between areas (F6, ⇧F6). Change their names and keys with `KeyFlowBuiltIns`, their words with `KeyFlowStrings`, and their colours with `KeyFlowStyle` (taken from the app's `Theme` by default). `panelBuilder` wraps or replaces any panel; `KeyFlow.of(context)` gives a custom panel everything it needs.

Hide a command from a place with `hiddenFrom: {KeySurface.palette}` (or `menuBar`, `helpSheet`, `prefixPanel`, `agents`).

## What stays the person's

An app that agents drive still has controls only the person may press: approving what an agent asks for, answering a question the app puts to the person, a switch that stops every agent. Wrap them in `KeyPersonOnly` and give their commands no keys and `hiddenFrom: {KeySurface.agents}`:

```dart
KeyPersonOnly(
  child: FilledButton(onPressed: approve, child: const Text('Allow')),
)
```

The person presses them as any other control. Agents cannot: jump mode puts no letters on them, an agent's script fails on a press, drag or typing that would land on one, the local bridge's `act` refuses them, and `run(id, byAgent: true)`, `runTool` and every bridge call refuse a command hidden from agents, including through the keys a script presses. `KeyJumpExclude` alone only keeps a control out of jump mode.

## Menus

Mark top-level groups `inMenuBar: true` (File, Edit, View) and put `KeyFlowMenuBar` inside the `KeyFlow`. On macOS the groups become the native menu bar, kept in step with where the focus is, after the standard app menu (About, Hide, Quit; replace it with `leading`); `trailing` adds Window or Help. With `drawOnOtherPlatforms: true`, other platforms get the same menus drawn above the app. An app with its own menu bar can use `platformMenusOf` or `menuBarChildrenOf`.

## People's own keys

Pass `keyOverrides` (full id to keys) to change any command's keys, built-ins included, and save what `onKeyOverridesChanged` reports after `controller.setKeys(id, keys)`. Swapping whole maps gives key profiles:

```dart
KeyFlow(
  keyOverrides: vim ? {'next': ['j', 'down'], 'previous': ['k', 'up']} : {},
  ...
)
```

## AI agents

The same commands reach an agent three ways.

**An app's own AI.** Give the model the commands in force as tools and run the one it calls:

```dart
final keys = KeyFlow.of(context);
final tools = keys.currentTree.toToolList();   // [{name, description, parameters}]
// ... the model calls a tool by name, with arguments ...
final result = await keys.runTool(toolCall.name, toolCall.arguments);
```

A command can take input from an agent or from code, in one of two ways. Both put the input's JSON schema in the tool's `parameters`, and a command with either and no `onRun` is for code and agents only, so it stays out of the menus, the palette and the panels.

**Typed values.** Declare what it takes; the values arrive checked, and a missing, unknown or mistyped one throws an `ArgumentError` before anything runs:

```dart
KeyCommand(
  id: 'add',
  label: 'Add an item',
  params: const [
    KeyParam(name: 'text', description: 'What to add'),
    KeyParam(name: 'list', required: false, choices: ['home', 'work']),
  ],
  onRunWithArgs: (context, args) => addItem(args.string('text'), list: args.maybeString('list')),
)
```

**Any JSON, with a result.** Give it an `inputSchema` (a JSON Schema object) and an `onInput`, whose return value goes back to the caller for the model to read:

```dart
KeyCommand(
  id: 'open_project',
  label: 'Open project',
  onRun: (context) => showProjectPicker(context),     // a person picks
  inputSchema: {
    'type': 'object',
    'properties': {'name': {'type': 'string'}},
    'required': ['name'],
  },
  onInput: (context, input) => openProject(input['name'] as String),
)
```

`toCommandList()` gives the same commands as plain data (id, label, path, keys from the top, shortcuts as shown, enabled, checked, params or input schema). `run(id)` runs a command or opens a group, and `run(id, input: {...})` runs it with input; `onCommandRun` tells the app, and so its AI, what the person just did. `spots` lists what is on screen to point at (see below).

**An agent in the browser** (such as Claude in Chrome). On the web, `KeyFlow(webBridge: 'keyFlow')` puts the same things on `window`, so the agent drives the app by name instead of guessing at pixels on Flutter's canvas:

```js
keyFlow.help()                                 // what follows, as text
keyFlow.commands()                             // what can run here
keyFlow.spots()                                // anchors on screen, with rects
await keyFlow.runTool('add', {text: 'Milk'})
await keyFlow.play({steps: [{do: 'tap', at: 'add'}]})   // 'finished' or 'stopped'
```

A failure rejects with an `Error` saying what went wrong. Any script in the page can then run every command, so turn it on only where that is wanted, such as a build for developers.

**An agent with a shell** (such as Claude Code), driving a desktop app. `KeyFlow(localBridge: 'my_app')` serves the same calls over HTTP on 127.0.0.1, plus what an agent outside the window needs to see it: `screen` (everything on screen from the accessibility tree: text, buttons, fields and their text, states such as checked or disabled, and where each is) and `screenshot` (a PNG of the app). It writes `~/.key_flow/bridges/my_app.json` with the address and a token, and removes it when the `KeyFlow` goes. key_flow's `tool/key_flow_bridge.sh` (copy it into your project) reads the file and makes the call:

```sh
tool/key_flow_bridge.sh my_app help                       # every call, as text
tool/key_flow_bridge.sh my_app screen                     # what is on screen
tool/key_flow_bridge.sh my_app act '{"label": "Name", "action": "setText", "text": "Milk"}'
tool/key_flow_bridge.sh my_app act '{"node": 42}'          # taps it
tool/key_flow_bridge.sh my_app run '{"id": "file.new"}'
tool/key_flow_bridge.sh my_app play '{"script": {"steps": [{"do": "tap", "at": "add"}]}}'
tool/key_flow_bridge.sh my_app screenshot /tmp/my_app.png
```

`act` does to anything `screen` lists what a screen reader would: `tap` (the default), `longPress`, `setText` with `text` (a text field without the focus is tapped first, as a screen reader does), `focus`, `increase`, `decrease`, `scrollUp`/`Down`/`Left`/`Right` or `dismiss`. Name it by its `node`, or by its `label`: the exact label first, else the one label that contains it, with `index` for the n-th of several. It reaches every named control, anchor or not. A window that is hidden or behind others stops drawing, so the bridge draws frames while a call runs, and `act`, `run` and `runTool` answer once what they started has begun to draw (or after 200 ms, if nothing draws). Whatever comes through a bridge is an agent's: see [What stays the person's](#what-stays-the-persons).

Underneath, each call is `POST <url>/<call>` with `Authorization: Bearer <token>` and its arguments as a JSON object. The answer is `{"result": ...}`, or `{"error": "..."}` with 400 (a bad call, or one that cannot run now), 401, 403, 404 or 405. Only the user who runs the app can read the file (600, in a 700 folder), and requests must come to `127.0.0.1` or `localhost` with the token, so a web page cannot reach it. Still, anything that reads the file can run every command: turn it on only in builds for developers, such as `localBridge: kDebugMode ? 'my_app' : null`. A sandboxed macOS app also needs `com.apple.security.network.server` in its entitlements, and writes the file inside its container (`~/Library/Containers/<bundle id>/Data/.key_flow/bridges/`); give the script that path, or set `localBridgeDirectory`. An app that crashed leaves its file behind; the script says so instead of failing to connect.

On macOS, add the accessibility notice below: the bridge reads the screen through semantics, and waits for macOS to turn them on before holding them on itself, since Flutter's macOS engine loses track of its accessibility tree (and can crash) when the app turns semantics on first.

**An agent driving the app from outside** (through accessibility and the keyboard, such as apprentice). Every linked control and panel line is a named button. On macOS its value is its shortcut, since macOS drops the accessibility hint, so an agent reads `button "Run" value="⌘R"` and can press the key. The palette and the shortcut sheet are readable text, and native menus show each shortcut.

On macOS, Flutter shows its controls to accessibility clients other than VoiceOver only once the window says a screen reader started. Add this to `macos/Runner/MainFlutterWindow.swift`, after `RegisterGeneratedPlugins` (key_flow reminds you in debug builds when it is missing):

```swift
DispatchQueue.main.async {
  NotificationCenter.default.post(
    name: NSNotification.Name("NSApplicationDidChangeAccessibilityEnhancedUserInterfaceNotification"),
    object: NSApp, userInfo: ["AXEnhancedUserInterface": true])
}
```

Flutter on macOS does not pass on a text field's label; put a visible label next to each field.

## Showing how it's done

A `KeyScript` plays steps on the real app while people watch: cursors glide to controls and press them for real (the app gets the same pointer events a person's press makes), text is typed a key at a time, pressed keys show as key caps, and captions tell the story. Use it for a tour, a "show me" button in help, or recording videos.

```dart
final end = await KeyFlow.of(context).play(const KeyScript(
  cursors: [
    KeyCursor(id: 'ana', kind: KeyCursorKind.mouse, label: 'Ana', color: Color(0xFFE91E63)),
    KeyCursor(id: 'ben', kind: KeyCursorKind.touch, label: 'Ben'),
  ],
  steps: [
    KeyStep.caption('Add something to the shared list'),
    KeyStep.tap('add'),
    KeyStep.type('Milk', at: 'new-item', submit: true),
    KeyStep.keys('g i'),
    KeyStep.together([
      KeyStep.hold('row-3/tick', cursor: 'ben'),
      KeyStep.point('inbox', cursor: 'ana'),
    ]),
    KeyStep.run('add', args: {'text': 'Eggs'}),
  ],
));
```

| Step | What happens |
|---|---|
| `point(at)` | the cursor moves there and rings it |
| `tap(at)`, `hold(at, duration:)` | a real tap or long press, after scrolling it into view |
| `drag(at, to: or by:, hold:)` | a real drag, optionally after a long press |
| `scrollTo(at, within:)` | swipes the list `within` until `at` shows, for rows not built yet |
| `type(text, at:, submit:)` | taps the field, types a key at a time, submits |
| `keys('meta+k')` | shows the keys and does what they do here |
| `run(id, args:)` (the step) | taps the command's control if one shows; with args, runs it as code |
| `caption(text)`, `wait(d)`, `waitFor(at)` | tell, pause, wait for something to show |
| `together([...])` | several cursors at once |

Steps name what they act on by **anchor**. `KeyTarget` and `KeyHint` are anchors already, named by their command's id; wrap anything else in `KeyAnchor(id: 'new-item', child: ...)`. When an id shows more than once, name an anchor around it (`row-3/tick`) or count in reading order (`tick[2]`); an id that matches several things, or none, fails with a list of what is on screen. A press on something covered fails rather than pressing what covers it, and so does a target that never stops moving.

Captions show in a card key_flow draws. To show them in your own widget (a tour bar), pass `KeyFlow(showCaptions: false)` and read `controller.caption`, which notifies as it changes.

Escape, `stopPlaying()` or a press of the person's own stops a script (`personPress: KeyPersonPress.ignored` keeps it playing, for recording; it differs while the app is [frozen](#freezing-all-but-one-place)); `play` then completes with `KeyPlayEnd.stopped`. Scripts also read and write JSON (`KeyScript.fromJson`, `toJson`), which is what the browser bridge takes. `speed: 2` plays twice as fast.

### Recording a script

Rather than write a script, do it once and keep what happened:

```dart
final keys = KeyFlow.of(context);
final recording = keys.startRecording();   // a "Recording" badge shows
recording.note('Add something to the list'); // a caption step
// ... use the app: tap, hold, drag, type, press keys, run commands ...
keys.stopRecording();
final json = recording.toJson();           // {script, misses}: log it, save it
await keys.play(KeyScript.fromJson(json['script']! as Map<String, Object?>));
```

What it writes down:

- **A press**: a tap, a hold or a drag, on the innermost anchor under it, named the shortest way that is unique (`tick`, then `row-3/tick`, then `tick[2]`). A press in a list scrolled since the last one gets a `scrollTo` first, when the list is in an anchor.
- **Typing**: a `type` step for the focused field; Enter on a one-line field adds `submit`.
- **Keys** key_flow handles, a sequence as one `keys` step (`g i`); ⌘ on Apple platforms and Ctrl elsewhere both write `meta`, so it plays back on either.
- **Commands** run from code, an agent, a menu or the palette, with their args, as `run` steps; a press that runs one records the press only.
- **Steps a script plays** while recording, as they are: an agent can drive the app by script and notes and record the lot.

What it can't replay, such as a press on something inside no anchor, goes in `misses` with where and why, rather than being left out silently. The press or keys that stop the recording are left out. In the browser: `await keyFlow.record()`, `await keyFlow.note('…')`, `await keyFlow.stopRecording()`.

## Freezing all but one place

A guided tour points at one thing and waits for the person to press it. `freeze` locks everything else:

```dart
final keys = KeyFlow.of(context);
final freeze = keys.freeze(
  except: {'add'},                  // anchors, named as in a script
  onRefused: () => hint.pulse(),    // a press was held back
  onPress: (spot, held) => next(),  // one began and ended on the spot
);
freeze.except = {'row-3/tick'};     // on to the next place
freeze.release();                   // safe to call twice
```

- **Held back outside the places left**: touches, clicks, drags, the wheel and hovering; shortcuts, typing and focus moves (Tab goes round the controls in the places left); the menus of `KeyFlowMenuBar`; and what a screen reader does, though it still reads everything. An open panel closes, and a field elsewhere loses the focus. Keys the app itself listens to through `HardwareKeyboard` still arrive there.
- **Places are looked up at every press**, so they may move, scroll, or be on a sheet opened later. One not on screen, or with something over it, lets nothing through. A press that starts on one is delivered whole, wherever it ends. A place that names several (`tick` on every row) lets each through.
- **Wrap what must always work** in `KeyFreezeExempt`, such as a Skip button.
- **Scripts still press anything.** While one plays, the person still reaches what the freeze leaves them, so Skip works; neither their press nor Escape stops the script unless you pass `personPress: KeyPersonPress.stops`.
- **The platform's Back** button and gesture are yours to handle: use `PopScope` if they should wait.

One freeze at a time: a second throws a `StateError`. It ends with its `KeyFlow`.

To look at the person's press before the app gets it, such as to turn away a tap where a long press is wanted, put a `KeyFreezeExempt` layer of your own over the place, then pass the right press on:

```dart
await keys.press('row-3', hold: const Duration(milliseconds: 600));
```

`press` touches the place at once, with no cursor and no travel, frozen or not. While frozen it goes through exempt layers to the place under them. It fails when the place is not on screen, covered or disabled, and while a script plays.

## Checking accessibility in tests

```dart
final handle = tester.ensureSemantics();
final view = tester.binding.renderViews.first;
final root = view.owner!.semanticsOwner!.rootSemanticsNode!;
expect(findAccessibilityIssues(root), isEmpty);   // unnamed, or no keyboard way in
handle.dispose();
```

## Upgrading from 0.6

`KeyFlowController.play` and `run` take `byAgent`, and `runTool` now refuses commands hidden from `KeySurface.agents`, as a model is an agent.

## Upgrading from 0.5

0.6 adds the local bridge for desktop apps; the web bridge's class covers both.

| 0.5 | 0.6 |
|---|---|
| `KeyFlowWebBridge(controller)` | `KeyFlowBridge(controller)` |
| `KeyFlowWebBridge.open(controller, name: …)` | `KeyFlowBridge.openOnWeb(controller, name: …)` |
| `bridge.help(name)` | `bridge.webHelp(name)`; `bridge.localHelp(url)` for the local bridge |

`KeyFlow(webBridge:)` is unchanged.

## Upgrading from 0.2

0.3 replaces the flat map of keys with the command tree.

| 0.2 | 0.3 |
|---|---|
| `KeyFlowControl(mappings:, callbacks:)` | `KeyCommand`s and `KeyGroup`s in `KeyFlow(commands:)` or `KeyFlowScope(commands:)` |
| `UniqueActionKey((c) => 'Label')` | `KeyCommand(id: 'x', label: 'Label')` |
| `KeyFlowFocus(control:)` | `KeyFlowScope(commands:)` |
| `[KeyActivator.logical(keyG), KeyActivator.logical(keyI)]` | `keys: ['g i']`, or a `KeyGroup` on `g` |
| `control.remap(key, …)` | `KeyFlow.of(context).setKeys('id', [...])` |
| `FocusHighlighter` | the focus ring of `KeyTarget` |
| help overlay and palette from the examples | built in |

`KeyActivator` and `FocusBuilder` stay. `KeyActivator` can also match a typed character, prints Enter as ↩ on Apple platforms, and its `toString()` shows the text form (`meta+enter`).

## Example

[example/lib/main.dart](https://github.com/dev-cetera/key_flow/blob/main/example/lib/main.dart): a projects app run entirely from the keyboard, with menus, nested groups, two areas, linked controls, a text field, Vim keys as a profile, a panel showing what agents see, live, a two-cursor tour (⌘⇧T, or "Show me around"), recording (⌘⇧R, or "Record", then "Play the recording"; the recording is logged as JSON), and a phone demo ([example/lib/phone_demo.dart](https://github.com/dev-cetera/key_flow/blob/main/example/lib/phone_demo.dart)): a shopping list whose "Show me" button plays fingertips that tap, hold, drag, swipe, scroll, slide, type and move between pages. On the web, open the console and try `keyFlow.help()`.

## License

MIT, see [LICENSE](https://raw.githubusercontent.com/dev-cetera/key_flow/main/LICENSE).

<!-- END _README_CONTENT -->

---

🔍 For more information, refer to the [API reference](https://pub.dev/documentation/key_flow/).

---

## 💬 Contributing and Discussions

This is an open-source project, and we warmly welcome contributions from everyone, regardless of experience level. Whether you're a seasoned developer or just starting out, contributing to this project is a fantastic way to learn, share your knowledge, and make a meaningful impact on the community.

### ☝️ Ways you can contribute

- **Raise a ticket:** Open an issue on the [GitHub repository](https://github.com/dev-cetera/key_flow/issues) for questions, bugs and feature requests.
- **Get in touch:** Email [hello@robertsolves.com.au](mailto:hello@robertsolves.com.au) if you would like to contribute or collaborate.
- **Share your ideas:** Every perspective matters, and your ideas can spark innovation.
- **Help others:** Engage with other users by offering advice, solutions, or troubleshooting assistance.
- **Report bugs:** Help us identify and fix issues to make the project more robust.
- **Suggest improvements or new features:** Your ideas can help shape the future of the project.
- **Help clarify documentation:** Good documentation is key to accessibility. You can make it easier for others to get started by improving or expanding our documentation.
- **Write articles:** Share your knowledge by writing tutorials, guides, or blog posts about your experiences with the project. It's a great way to contribute and help others learn.

No matter how you choose to contribute, your involvement is greatly appreciated and valued!

## 👤 Author & Contact

- Website: [robertsolves.com.au](https://robertsolves.com.au)
- Organization: [dev-cetera.com](https://dev-cetera.com)
- Email: [robert@dev-cetera.com](mailto:robert@dev-cetera.com) or [hello@robertsolves.com.au](mailto:hello@robertsolves.com.au)

## LICENSE

This project is released under the [MIT License](https://raw.githubusercontent.com/dev-cetera/key_flow/main/LICENSE). See [LICENSE](https://raw.githubusercontent.com/dev-cetera/key_flow/main/LICENSE) for more information.
