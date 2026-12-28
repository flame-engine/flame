import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flame_cli/src/project_files.dart';
import 'package:flame_cli/src/run_instance.dart';

/// The request that the `reload`, `restart`, `stop` and `status` commands send
/// to `flame run`, as one line on the control port.
enum RunRequest(
  /// The key that `flutter run` expects for the request, or null when `flame
  /// run` answers the request itself.
  final String? key,
) {
  reload('r'),
  restart('R'),
  stop('q'),
  status(null),
}

/// The response of `flame run` to a [RunRequest], sent back as one line of
/// JSON on the control port.
class const RunResponse({
  /// Whether the request succeeded.
  required final bool ok,

  /// The line that `flutter run` printed when it was done, or why the
  /// request failed.
  required final String message,

  /// All the lines that `flutter run` printed while the request ran.
  final List<String> output = const [],

  /// What `flame run` reports about itself, for a [RunRequest.status].
  final RunStatus? status,
}) {
  factory RunResponse.fromJson(Map<String, dynamic> json) {
    final status = json['status'] as Map<String, dynamic>?;
    return RunResponse(
      ok: json['ok'] == true,
      message: json['message'] as String? ?? '',
      output: (json['output'] as List? ?? const []).cast<String>(),
      status: status == null ? null : RunStatus.fromJson(status),
    );
  }

  Map<String, Object> toJson() {
    return {
      'ok': ok,
      'message': message,
      'output': output,
      if (status case final status?) 'status': status.toJson(),
    };
  }
}

/// What a `flame run` reports about itself and the `flutter run` that it
/// manages.
class const RunStatus({
  /// The directory of the project that the game was started in.
  required final String projectDirectory,

  /// The loopback port that `flame run` accepts [RunRequest]s on.
  required final int controlPort,

  /// The process id of `flutter run`.
  required final int processId,

  /// The Dart VM Service URI of the game, which is null while the game is
  /// still starting.
  final String? vmServiceUri,

  /// The name of the instance, which is null while the game is still starting
  /// if it is named after its device.
  final String? name,

  /// The device that the game runs on, which is null while the game is still
  /// starting.
  final String? device,
}) {
  factory RunStatus.fromJson(Map<String, dynamic> json) {
    return RunStatus(
      projectDirectory: json['projectDirectory'] as String,
      controlPort: json['controlPort'] as int,
      processId: json['processId'] as int,
      vmServiceUri: json['vmServiceUri'] as String?,
      name: json['name'] as String?,
      device: json['device'] as String?,
    );
  }

  Map<String, Object> toJson() {
    return {
      'name': ?name,
      'device': ?device,
      'projectDirectory': projectDirectory,
      'controlPort': controlPort,
      'processId': processId,
      'vmServiceUri': ?vmServiceUri,
    };
  }
}

/// Manages a `flutter run` [process] that was started by `flame run`.
///
/// It mirrors the output of the process to the terminal and to the log file
/// of the project, forwards the [input] of the terminal to the process, and
/// accepts [RunRequest]s on a loopback port that is written to the control
/// port file of the project. A reload or restart request presses the
/// corresponding key in `flutter run` and responds with the line that
/// `flutter run` prints when it is done, as JSON with `ok`, `message` and
/// `output` fields. A stop request presses `q` and responds once the process
/// has exited and the files of the project have been cleaned up, and a status
/// request responds right away with the project directory, the control port,
/// the process id of `flutter run` and the Dart VM Service URI of the game.
///
/// Several games can run from the same project at once, each with its own
/// [RunInstance], whose Dart VM Service URI file `flutter run` has to write to.
/// The commands go to the one that was started last, unless they are given
/// the name of another one. A controller owns the files of the project as long
/// as the control port file holds its port. When a newer `flame run` takes them
/// over, the controller only writes to the files of its instance, and when the
/// newer run stops, the last one that was started before it takes them back.
class RunController({
  required final Process process,
  required final RunInstance instance,

  /// The server that listens on the control port of the [instance].
  required final ServerSocket server,
  final Stream<List<int>>? input,
  StringSink? out,
  StringSink? err,
  final Duration responseTimeout = const Duration(minutes: 2),

  /// How often the control port file is checked to find out whether a newer
  /// `flame run` has taken over the project, or has stopped again.
  final Duration ownershipCheckInterval = const Duration(seconds: 1),

  /// How often the Dart VM Service URI is looked for while the game starts.
  final Duration uriCheckInterval = const Duration(milliseconds: 100),
}) {
  final StringSink _out = out ?? stdout;
  final StringSink _err = err ?? stderr;

  final _lines = StreamController<String>.broadcast();
  Future<void> _requests = Future.value();
  bool _exited = false;
  bool _ownsFiles = true;
  int _checksWithoutOwner = 0;

  /// The log of the project, while the files of the project are owned.
  IOSink? _log;
  late final IOSink _instanceLog;
  String? _vmServiceUri;
  final _stopped = Completer<void>();

  static final _resultLine = RegExp(
    r'^(Reloaded (application|\d+ (of \d+ )?(library|libraries))|'
    'Restarted application|'
    'Reload rejected|Hot reload was rejected|Try again after fixing)',
  );

  static final _launchLine = RegExp(
    '^Launching .+ on (.+) in (debug|profile|release) mode',
  );

  Directory get _projectDirectory => instance.projectDirectory;
  File get _controlPortFile =>
      projectFile(_projectDirectory, controlPortFileName);
  File get _vmServiceUriFile =>
      projectFile(_projectDirectory, vmServiceUriFileName);
  File get _logFile => projectFile(_projectDirectory, logFileName);

  /// Runs until the process exits, and returns its exit code.
  Future<int> run() async {
    _logFile.createSync(recursive: true);
    _log = _logFile.openWrite();
    _instanceLog = instance.logFile.openWrite();

    // The URI of the game that owned the files before belongs to another port.
    if (_vmServiceUriFile.existsSync()) {
      _vmServiceUriFile.deleteSync();
    }
    _controlPortFile.writeAsStringSync('${server.port}');
    server.listen(_handleConnection);

    final subscriptions = <StreamSubscription<Object?>>[
      _mirror(process.stdout, _out),
      _mirror(process.stderr, _err),
      if (input != null) input!.listen(_forwardInput, onError: (_) {}),
    ];

    _out.writeln(
      'flame run: reload, restart, stop and status reach this game on port '
      '${server.port}.',
    );
    _printName();
    final ownershipTimer = Timer.periodic(
      ownershipCheckInterval,
      (_) => _checkOwnership(),
    );
    final uriTimer = Timer.periodic(uriCheckInterval, (timer) {
      if (_findVmServiceUri() != null) {
        timer.cancel();
      }
    });

    try {
      return await process.exitCode;
    } finally {
      _exited = true;
      ownershipTimer.cancel();
      uriTimer.cancel();
      await server.close();
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      await _lines.close();
      await _log?.close();
      await _instanceLog.close();
      await _naming;
      instance.stop();
      if (_ownsFiles) {
        for (final file in [_controlPortFile, _vmServiceUriFile]) {
          if (file.existsSync()) {
            file.deleteSync();
          }
        }
      }
      _stopped.complete();
    }
  }

  bool _isCheckingOwnership = false;

  Future<void> _checkOwnership() async {
    if (_isCheckingOwnership) {
      return;
    }
    _isCheckingOwnership = true;
    try {
      await _updateOwnership();
    } finally {
      _isCheckingOwnership = false;
    }
  }

  Future<void> _updateOwnership() async {
    final String? owner;
    try {
      owner = _controlPortFile.existsSync()
          ? _controlPortFile.readAsStringSync().trim()
          : null;
    } on FileSystemException {
      return;
    }

    if (owner != null) {
      _checksWithoutOwner = 0;
    }
    if (owner == '${server.port}') {
      _ownsFiles = true;
    } else if (owner == null) {
      // The newer flame run has stopped and removed the files. The last one
      // that was started before it takes the project back, so the others wait
      // for one check for each that was started after them.
      final newerInstances = await Future.wait([
        for (final other in RunInstance.all(_projectDirectory))
          if (other.id.compareTo(instance.id) > 0) other.isRunning(),
      ]);
      final waitingFor = newerInstances.where((isRunning) => isRunning).length;
      // This can have changed while the others were asked.
      if (_exited || _controlPortFile.existsSync()) {
        return;
      }
      if (_checksWithoutOwner++ < waitingFor) {
        return;
      }
      _controlPortFile.writeAsStringSync('${server.port}');
      final uri = _vmServiceUri;
      if (uri != null) {
        _vmServiceUriFile.writeAsStringSync(uri);
      }
      if (!_ownsFiles) {
        _ownsFiles = true;
        _log = _logFile.openWrite();
      }
    } else if (_ownsFiles) {
      _ownsFiles = false;
      _log?.close();
      _log = null;
    }
  }

  StreamSubscription<List<int>> _mirror(
    Stream<List<int>> stream,
    StringSink sink,
  ) {
    final broadcast = stream.asBroadcastStream();
    broadcast.transform(utf8.decoder).transform(const LineSplitter()).listen((
      line,
    ) {
      _log?.writeln(line);
      _instanceLog.writeln(line);
      _lines.add(line);
      _findDevice(line);
    });
    return broadcast.listen((bytes) => sink.write(utf8.decode(bytes)));
  }

  Future<void>? _naming;

  /// Reads the device that the game runs on from the output of `flutter run`,
  /// and names the instance after it if it has no name yet.
  void _findDevice(String line) {
    if (_exited || instance.device != null) {
      return;
    }
    final device = _launchLine.firstMatch(line)?[1];
    if (device == null) {
      return;
    }
    instance.device = device;
    if (instance.name == null) {
      _naming = instance.claimName(device).then((_) => _printName());
    }
  }

  void _printName() {
    if (instance.name case final name?) {
      _out.writeln(
        'flame run: this instance is called $name, pass --$instanceOption to '
        'choose it when several are running.',
      );
    }
  }

  void _forwardInput(List<int> bytes) {
    try {
      process.stdin.add(bytes);
    } on Object {
      // The process has stopped reading, which is reported by its exit code.
    }
  }

  void _handleConnection(Socket socket) {
    utf8.decoder
        .bind(socket)
        .transform(const LineSplitter())
        .first
        .then((line) async {
          final request = RunRequest.values
              .where((request) => request.name == line.trim())
              .firstOrNull;
          final response = switch (request) {
            null => RunResponse(ok: false, message: 'Unknown request: $line'),
            RunRequest.status => _status(),
            _ => await _enqueue(request),
          };
          socket.writeln(json.encode(response.toJson()));
          await socket.flush();
          await socket.close();
        })
        .catchError((Object _) {
          socket.destroy();
        });
  }

  Future<RunResponse> _enqueue(RunRequest request) {
    final result = _requests.then((_) => _perform(request));
    _requests = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  RunResponse _status() {
    return RunResponse(
      ok: true,
      message: 'flutter run is running.',
      status: RunStatus(
        projectDirectory: _projectDirectory.path,
        controlPort: server.port,
        processId: process.pid,
        vmServiceUri: _findVmServiceUri(),
        name: instance.name,
        device: instance.device,
      ),
    );
  }

  /// The Dart VM Service URI of the game, which is also written to the file of
  /// the project when it is found and the files of the project are owned.
  String? _findVmServiceUri() {
    if (_vmServiceUri != null) {
      return _vmServiceUri;
    }
    try {
      final uri = instance.vmServiceUriFile.readAsStringSync().trim();
      if (uri.isEmpty) {
        return null;
      }
      if (_controlPortFile.existsSync() &&
          _controlPortFile.readAsStringSync().trim() == '${server.port}') {
        _vmServiceUriFile.writeAsStringSync(uri);
      }
      return _vmServiceUri = uri;
    } on FileSystemException {
      return null;
    }
  }

  Future<RunResponse> _stop() async {
    if (!_exited) {
      try {
        process.stdin.writeln(RunRequest.stop.key);
        await process.stdin.flush();
      } on Object {
        // The process has already stopped reading, so it is exiting.
      }
    }
    try {
      await _stopped.future.timeout(responseTimeout);
      return const RunResponse(ok: true, message: 'Stopped the game.');
    } on TimeoutException {
      return RunResponse(
        ok: false,
        message:
            'flutter run did not stop within ${responseTimeout.inSeconds} '
            'seconds.',
      );
    }
  }

  Future<RunResponse> _perform(RunRequest request) async {
    if (request == RunRequest.stop) {
      return await _stop();
    }
    if (_exited) {
      return const RunResponse(
        ok: false,
        message: 'flutter run has already stopped.',
      );
    }
    final output = <String>[];
    final done = Completer<String>();
    final subscription = _lines.stream.listen(
      (line) {
        output.add(line);
        if (!done.isCompleted && _resultLine.hasMatch(line)) {
          done.complete(line);
        }
      },
      onDone: () {
        if (!done.isCompleted) {
          done.complete('flutter run stopped before it reported the result.');
        }
      },
    );
    try {
      process.stdin.writeln(request.key);
      await process.stdin.flush();
      final message = await done.future.timeout(
        responseTimeout,
        onTimeout: () =>
            'flutter run did not report the result within '
            '${responseTimeout.inSeconds} seconds.',
      );
      final ok =
          message.startsWith('Reloaded') || message.startsWith('Restarted');
      return RunResponse(ok: ok, message: message, output: output);
    } finally {
      await subscription.cancel();
    }
  }
}
