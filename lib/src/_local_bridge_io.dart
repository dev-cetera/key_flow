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
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';

import '_platform_semantics.dart';
import 'key_flow_bridge.dart';

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// Serves [bridge] on 127.0.0.1 and writes `<directory>/<name>.json`
/// (`{name, url, token, pid}`, readable by the user only). Returns what
/// closes it: the server stops and the file goes. A bridge that cannot
/// start is reported as a Flutter error, never silently missing.
VoidCallback openLocalBridge(
  KeyFlowBridge bridge,
  String name,
  String? directory,
) {
  final opening =
      LocalBridgeServer.start(
        bridge,
        name: name,
        directory: directory,
      ).then<LocalBridgeServer?>(
        (server) => server,
        onError: (Object error, StackTrace stack) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stack,
              library: 'key_flow',
              context: ErrorDescription(
                'while opening the local bridge "$name"',
              ),
            ),
          );
          return null;
        },
      );
  return () => unawaited(opening.then((server) => server?.close()));
}

// ░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░░

/// The local bridge's HTTP server. Exposed to key_flow's own tests through
/// [start]; apps use [KeyFlow.localBridge].
@visibleForTesting
final class LocalBridgeServer {
  LocalBridgeServer._(
    this._bridge,
    this._server,
    this.token,
    this.file,
    this._semantics,
  );

  final KeyFlowBridge _bridge;
  final HttpServer _server;
  final SemanticsHandle _semantics;

  /// What every request must carry as `Authorization: Bearer <token>`.
  final String token;

  /// The file that says where the bridge is.
  final File file;

  /// Where the bridge answers, such as `http://127.0.0.1:53124`.
  String get url => 'http://${_server.address.address}:${_server.port}';

  /// Where the bridge files go when the app names no directory:
  /// `~/.key_flow/bridges`.
  static String defaultDirectory() {
    final home = Platform.isWindows
        ? Platform.environment['USERPROFILE']
        : Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      throw StateError(
        'No home folder to put the local bridge file in: give '
        'KeyFlow.localBridgeDirectory',
      );
    }
    return '$home/.key_flow/bridges';
  }

  static Future<LocalBridgeServer> start(
    KeyFlowBridge bridge, {
    required String name,
    String? directory,
  }) async {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(name)) {
      throw ArgumentError.value(
        name,
        'name',
        'use letters, digits, - and _ (it names the bridge file)',
      );
    }
    final folder = Directory(directory ?? defaultDirectory());
    await folder.create(recursive: true);
    await _ownerOnly(folder.path, '700');
    final semantics = await holdSemanticsSafely();
    final HttpServer server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } catch (_) {
      semantics.dispose();
      rethrow;
    }
    final random = Random.secure();
    final token = base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
    final file = File('${folder.path}/$name.json');
    final bridgeServer = LocalBridgeServer._(
      bridge,
      server,
      token,
      file,
      semantics,
    );
    try {
      await bridgeServer._writeFile(name);
    } catch (_) {
      await bridgeServer.close();
      rethrow;
    }
    server.listen(bridgeServer._handle);
    return bridgeServer;
  }

  /// Written to a temporary name made owner-only before the token goes in,
  /// then renamed, so no one else ever reads it and no reader sees half.
  Future<void> _writeFile(String name) async {
    final partial = File('${file.path}.partial-$pid');
    await partial.writeAsString('');
    await _ownerOnly(partial.path, '600');
    await partial.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'name': name,
        'url': url,
        'token': token,
        'pid': pid,
        'help': 'POST $url/help',
      }),
    );
    await partial.rename(file.path);
  }

  static Future<void> _ownerOnly(String path, String mode) async {
    // Windows keeps the home folder to its user already.
    if (Platform.isWindows) return;
    final result = await Process.run('chmod', [mode, path]);
    if (result.exitCode != 0) {
      throw FileSystemException(
        'Could not make it readable by the user only: ${result.stderr}',
        path,
      );
    }
  }

  /// Stops serving and removes the file, unless another bridge of the same
  /// name has written its own since.
  Future<void> close() async {
    _semantics.dispose();
    await _server.close(force: true);
    try {
      if (file.existsSync() && file.readAsStringSync().contains(token)) {
        file.deleteSync();
      }
    } on FileSystemException {
      // Already gone.
    }
  }

  // ── Requests ──────────────────────────────────────────────────────────────

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    try {
      final refusal = _refusal(request);
      if (refusal != null) {
        await _answer(response, refusal.$1, {'error': refusal.$2});
        return;
      }
      final call = request.uri.pathSegments.single;
      final args = await _arguments(request);
      if (call == 'screenshot') {
        final png = await _drawingWhile(_bridge.screenshot);
        response.headers.contentType = ContentType('image', 'png');
        response.add(png);
        await response.close();
        return;
      }
      final result = await _drawingWhile(() => _call(call, args));
      await _answer(response, HttpStatus.ok, {'result': result});
    } on _UnknownCall catch (error) {
      await _answer(response, HttpStatus.notFound, {'error': error.message});
    } on ArgumentError catch (error) {
      await _answer(response, HttpStatus.badRequest, {'error': '$error'});
    } on FormatException catch (error) {
      await _answer(response, HttpStatus.badRequest, {'error': '$error'});
    } on StateError catch (error) {
      await _answer(response, HttpStatus.badRequest, {'error': error.message});
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'key_flow',
          context: ErrorDescription('while answering a local bridge call'),
        ),
      );
      await _answer(response, HttpStatus.internalServerError, {
        'error': '$error',
      });
    }
  }

  /// Why [request] is refused, or null: only POST, only with the token, only
  /// to this address (a web page that rebinds a name to 127.0.0.1 sends its
  /// own Host), and only one call per path.
  (int, String)? _refusal(HttpRequest request) {
    if (request.method != 'POST') {
      return (HttpStatus.methodNotAllowed, 'Use POST');
    }
    final host = request.headers.host;
    if (host != '127.0.0.1' && host != 'localhost') {
      return (HttpStatus.forbidden, 'Only 127.0.0.1 or localhost');
    }
    final given = request.headers.value(HttpHeaders.authorizationHeader);
    if (given == null || !_sameText(given, 'Bearer $token')) {
      return (
        HttpStatus.unauthorized,
        'Send "Authorization: Bearer <token>" with the token from the bridge '
            'file',
      );
    }
    if (request.uri.pathSegments.length != 1) {
      return (HttpStatus.notFound, 'POST /<call>; POST /help lists them');
    }
    return null;
  }

  /// Runs [work] with frames drawn every [_kFrame] while it runs, when the
  /// app is not drawing them itself: a window that is hidden, minimised or
  /// behind others stops its frames, and an agent driving it from out of
  /// the person's way would otherwise wait on animations that never move
  /// and read a screen that never changes.
  static Future<T> _drawingWhile<T>(Future<T> Function() work) async {
    final binding = SchedulerBinding.instance;
    if (binding.framesEnabled) return work();
    var working = true;
    Future<void> draw() async {
      while (working) {
        binding.scheduleForcedFrame();
        await Future<void>.delayed(_kFrame);
      }
    }

    final drawing = draw();
    try {
      return await work();
    } finally {
      working = false;
      await drawing;
    }
  }

  static const _kFrame = Duration(milliseconds: 16);

  static bool _sameText(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }

  static Future<Map<String, Object?>> _arguments(HttpRequest request) async {
    final text = await utf8.decodeStream(request);
    if (text.trim().isEmpty) return const {};
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('Send the arguments as a JSON object');
    }
    return {
      for (final MapEntry(:key, :value) in decoded.entries) '$key': value,
    };
  }

  Future<Object?> _call(String call, Map<String, Object?> args) async {
    String text(String name) {
      final value = args[name];
      if (value is! String) {
        throw ArgumentError.value(value, name, 'expected text');
      }
      return value;
    }

    final bridge = _bridge;
    switch (call) {
      case 'help':
        return bridge.localHelp(url);
      case 'commands':
        return bridge.commands();
      case 'tools':
        return bridge.tools();
      case 'spots':
        return bridge.spots();
      case 'screen':
        return bridge.screen();
      case 'act':
        int? whole(String name) {
          final value = args[name];
          if (value == null) return null;
          if (value is! int) {
            throw ArgumentError.value(value, name, 'expected a whole number');
          }
          return value;
        }
        String? maybeText(String name) {
          final value = args[name];
          if (value == null) return null;
          if (value is! String) {
            throw ArgumentError.value(value, name, 'expected text');
          }
          return value;
        }
        return bridge.act(
          node: whole('node'),
          label: maybeText('label'),
          index: whole('index'),
          action: maybeText('action') ?? 'tap',
          text: maybeText('text'),
        );
      case 'run':
        return bridge.run(text('id'), args['args']);
      case 'runTool':
        return bridge.runTool(text('name'), args['args']);
      case 'play':
        return bridge.play(args['script']);
      case 'stop':
        bridge.stop();
        return null;
      case 'record':
        bridge.record();
        return null;
      case 'note':
        bridge.note(text('text'));
        return null;
      case 'recording':
        return bridge.recording();
      case 'stopRecording':
        return bridge.stopRecording();
    }
    throw _UnknownCall(call);
  }

  static Future<void> _answer(
    HttpResponse response,
    int status,
    Map<String, Object?> body,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }
}

final class _UnknownCall implements Exception {
  _UnknownCall(String call)
    : message = 'No call "$call"; POST /help lists them';

  final String message;
}
