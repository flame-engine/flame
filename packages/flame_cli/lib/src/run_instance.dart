import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:flame_cli/src/commands/control_commands.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/project_files.dart';
import 'package:flame_cli/src/run_controller.dart';
import 'package:io/io.dart';
import 'package:path/path.dart' as p;

/// The name of the option that chooses one of the running instances of a
/// project.
const instanceOption = 'instance';

/// The files of one `flame run`, in a [directory] of their own, so that several
/// instances of a project can run at the same time.
///
/// The control port and the Dart VM Service URI only exist while the instance
/// runs. The log and the name are kept, until the next instance with the same
/// name is started.
class RunInstance._(
  final Directory projectDirectory,
  final Directory directory,
) {
  static const _infoFileName = 'info.json';

  /// Registers a new instance of the project in [projectDirectory], which
  /// accepts requests on [server].
  factory RunInstance.create(Directory projectDirectory, ServerSocket server) {
    final parent = _instancesDirectory(projectDirectory)
      ..createSync(recursive: true);
    // A port that is free now was left behind by an instance that was killed.
    for (final other in all(projectDirectory)) {
      if (other.controlPort == server.port) {
        other.stop();
      }
    }
    // The ids sort by when the instances were started.
    final id = '${DateTime.now().microsecondsSinceEpoch}-${server.port}';
    // An instance that is listed always has its port, since one without it is
    // taken for one that has stopped.
    final unfinished = Directory(p.join(parent.path, '.$id'))..createSync();
    File(
      p.join(unfinished.path, controlPortFileName),
    ).writeAsStringSync('${server.port}');
    return RunInstance._(
      projectDirectory,
      unfinished.renameSync(p.join(parent.path, id)),
    );
  }

  /// All the instances of the project in [projectDirectory] that have files,
  /// in the order that they were started, including the ones that stopped.
  static List<RunInstance> all(Directory projectDirectory) {
    final directory = _instancesDirectory(projectDirectory);
    if (!directory.existsSync()) {
      return [];
    }
    return [
      for (final entity in directory.listSync())
        if (entity is Directory && !p.basename(entity.path).startsWith('.'))
          RunInstance._(projectDirectory, entity),
    ]..sort((a, b) => a.id.compareTo(b.id));
  }

  static Directory _instancesDirectory(Directory projectDirectory) {
    return Directory(
      p.join(flameDirectory(projectDirectory).path, 'instances'),
    );
  }

  String get id => p.basename(directory.path);

  File get controlPortFile => _file(controlPortFileName);
  File get vmServiceUriFile => _file(vmServiceUriFileName);
  File get logFile => _file(logFileName);

  File _file(String name) => File(p.join(directory.path, name));

  /// The name that the instance is chosen by, which is null until the device
  /// that it runs on is known if it wasn't given one.
  String? get name => _info['name'] as String?;

  /// The device that the instance runs on, as Flutter calls it.
  String? get device => _info['device'] as String?;
  set device(String? device) => _info = {..._info, 'device': device};

  Map<String, dynamic> get _info {
    try {
      return json.decode(_file(_infoFileName).readAsStringSync())
          as Map<String, dynamic>;
    } on Object {
      // The file doesn't exist yet, or it is being written.
      return {};
    }
  }

  set _info(Map<String, dynamic> info) {
    _file(_infoFileName).writeAsStringSync(json.encode(info));
  }

  /// The control port of the instance, or null if it has stopped.
  int? get controlPort {
    try {
      return int.tryParse(controlPortFile.readAsStringSync().trim());
    } on FileSystemException {
      return null;
    }
  }

  /// Whether something listens on the control port of the instance, which is
  /// not the case if its `flame run` was killed.
  Future<bool> isRunning() async {
    final port = controlPort;
    if (port == null) {
      return false;
    }
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 5),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  /// Gives the instance the name [wanted], with a number after it if another
  /// running instance of the project has that name.
  ///
  /// With [isExact] the name is not changed, and an [UsageException] with
  /// [usage] is thrown instead. The files that a stopped instance with the same
  /// name left behind are deleted.
  Future<void> claimName(
    String wanted, {
    bool isExact = false,
    String usage = '',
  }) {
    // The lock of the file only keeps other processes out.
    final claim = _lastClaim.then(
      (_) => _withLock(
        () => _claimName(wanted, isExact: isExact, usage: usage),
      ),
    );
    _lastClaim = claim.then((_) {}, onError: (_) {});
    return claim;
  }

  static Future<void> _lastClaim = Future.value();

  /// Runs [action] while no other `flame run` of the project does, so that two
  /// that are started at the same time can't get the same name.
  Future<void> _withLock(Future<void> Function() action) async {
    final file = await File(
      p.join(directory.parent.path, '.lock'),
    ).open(mode: FileMode.append);
    try {
      await file.lock(FileLock.blockingExclusive);
      await action();
    } finally {
      // This releases the lock too.
      await file.close();
    }
  }

  Future<void> _claimName(
    String wanted, {
    required bool isExact,
    required String usage,
  }) async {
    final others = [
      for (final instance in all(projectDirectory))
        if (instance.id != id) (instance, await instance.isRunning()),
    ];
    bool isTaken(String name) => others.any(
      (other) => other.$2 && _isSameName(other.$1.name, name),
    );

    if (isExact && isTaken(wanted)) {
      throw UsageException(
        'An instance with the name $wanted is already running, choose another '
        'name with --$instanceOption.',
        usage,
      );
    }
    var name = wanted;
    for (var i = 2; isTaken(name); i++) {
      name = '$wanted-$i';
    }
    _info = {..._info, 'name': name};

    for (final (instance, isRunning) in others) {
      final otherName = instance.name;
      if (!isRunning && (otherName == null || _isSameName(otherName, name))) {
        instance.delete();
      }
    }
  }

  /// Marks the instance as stopped, which keeps its log if it has a name.
  void stop() {
    if (name == null) {
      delete();
      return;
    }
    for (final file in [controlPortFile, vmServiceUriFile]) {
      if (file.existsSync()) {
        file.deleteSync();
      }
    }
  }

  void delete() {
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  }
}

bool _isSameName(String? a, String? b) {
  return a != null && a.toLowerCase() == b?.toLowerCase();
}

/// Adds the `--instance` option, which chooses one of the running instances of
/// the project.
void addInstanceOption(ArgParser argParser) {
  argParser.addOption(
    instanceOption,
    help:
        'The name of the running instance of the project that the command is '
        'for, as listed by the status command. Only needed when the project '
        'was started several times, for example on several devices, and the '
        'command is not for the one started last.',
  );
}

/// Reads the option that [addInstanceOption] added.
///
/// Throws an [UsageException] with [usage] if the instance is also chosen by
/// `--uri` or `--port`.
String? parseInstanceOption(ArgResults argResults, String usage) {
  final instance = argResults.option(instanceOption);
  if (instance == null) {
    return null;
  }
  for (final other in ['uri', 'port']) {
    if (argResults.options.contains(other) &&
        argResults.option(other) != null) {
      throw UsageException(
        '--$instanceOption cannot be combined with --$other.',
        usage,
      );
    }
  }
  return instance;
}

/// The instances that run of the project that [workingDirectory] is in, in the
/// order that they were started.
Future<List<RunStatus>> findRunningInstances(Directory workingDirectory) async {
  final instances = _findInstances(
    workingDirectory,
    (instance) => instance.controlPort != null,
  );
  final statuses = await Future.wait(
    instances.map((instance) async {
      final port = instance.controlPort;
      if (port == null) {
        return null;
      }
      try {
        final response = await sendRunRequest(
          workingDirectory,
          RunRequest.status,
          port: port,
        );
        final status = response.status;
        // The port of an instance that was killed can belong to a game of
        // another project now.
        return status != null &&
                p.equals(
                  status.projectDirectory,
                  instance.projectDirectory.path,
                )
            ? status
            : null;
      } on FlameCliException {
        // The instance was killed, or stopped just now.
        return null;
      }
    }),
  );
  return statuses.nonNulls.toList();
}

/// Finds the running instance with the given [name], or if there is none the
/// one that runs on the device with that name.
///
/// Throws a [FlameCliException] if there is not exactly one.
Future<RunStatus> findRunningInstance(
  Directory workingDirectory,
  String name,
) async {
  final instances = await findRunningInstances(workingDirectory);
  var matches = instances.where((i) => _isSameName(i.name, name)).toList();
  if (matches.isEmpty) {
    matches = instances.where((i) => _isSameName(i.device, name)).toList();
  }
  if (matches.length == 1) {
    return matches.single;
  }
  throw FlameCliException(
    matches.length > 1
        ? 'Several running instances match $name, choose one with --port or '
              '--uri: ${matches.map(formatInstance).join(', ')}.'
        : instances.isEmpty
        ? 'No instance of the project that was started with `flame run` is '
              'running.'
        : 'No running instance is called $name, the running ones are: '
              '${instances.map(formatInstance).join(', ')}.',
    exitCode: ExitCode.unavailable,
  );
}

/// Finds the Dart VM Service URI of the running instance with the given
/// [name], see [findRunningInstance].
Future<String> findInstanceVmServiceUri(
  Directory workingDirectory,
  String name,
) async {
  final status = await findRunningInstance(workingDirectory, name);
  final uri = status.vmServiceUri;
  if (uri == null) {
    throw FlameCliException(
      'The instance ${formatInstance(status)} is still starting, it has not '
      'reported its Dart VM Service URI yet.',
      exitCode: ExitCode.unavailable,
    );
  }
  return uri;
}

/// Finds the last instance with the given [name], or on the device with that
/// name, that has a log. It doesn't have to be running anymore.
RunInstance? findInstanceWithLog(Directory workingDirectory, String name) {
  final instances = _findInstances(
    workingDirectory,
    (instance) => instance.logFile.existsSync(),
  );
  return instances.where((i) => _isSameName(i.name, name)).lastOrNull ??
      instances.where((i) => _isSameName(i.device, name)).lastOrNull;
}

/// Describes an instance by its name, device and port, for messages.
String formatInstance(RunStatus status) {
  final RunStatus(:name, :device, :controlPort) = status;
  return '${name ?? 'unnamed'} (${device == null ? '' : '$device, '}port '
      '$controlPort)';
}

/// The instances that pass the [test], of the closest project that has any,
/// looking in [directory] and then in each of its parents.
List<RunInstance> _findInstances(
  Directory directory,
  bool Function(RunInstance) test,
) {
  var current = directory.absolute;
  while (true) {
    final instances = RunInstance.all(current).where(test).toList();
    final parent = current.parent;
    if (instances.isNotEmpty || parent.path == current.path) {
      return instances;
    }
    current = parent;
  }
}
