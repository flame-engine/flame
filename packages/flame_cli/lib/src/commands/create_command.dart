import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:flame_cli/src/agent_files.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/commands/run_command.dart';
import 'package:flame_cli/src/create_templates.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:io/io.dart';
import 'package:path/path.dart' as p;

/// Creates a new Flame game, the same way `flutter create` creates a new
/// Flutter app: without questions, with sensible defaults, and with options
/// to change them.
///
/// It runs `flutter create` for the platform folders and the pubspec, writes
/// the files of the chosen template on top, and adds the Flame packages with
/// `flutter pub add`, so that the newest compatible versions are used.
///
/// It also sets the game up for AI coding agents, with an `AGENTS.md` and the
/// skills that the `flame` package ships. The game is usable without the
/// skills, so failing to install them is only a warning.
///
/// With `--json`, the output of `flutter` goes to the standard error, so that
/// the standard output only holds the result.
class CreateCommand(
  @override final StringSink out,
  final Directory workingDirectory, {
  ProcessStarter? startProcess,
  StringSink? err,
}) extends Command<int> with JsonOutput implements TakesPositionalArguments {
  this {
    argParser
      ..addOption(
        'project-name',
        help:
            'The name of the game, which has to be a valid Dart package name. '
            'Defaults to the name of the output directory.',
      )
      ..addOption(
        'org',
        help:
            'The organization responsible for the game, in reverse domain '
            'name notation. It is used for the bundle and package identifiers.',
        defaultsTo: 'com.example',
      )
      ..addOption(
        'description',
        help: 'The description that ends up in the pubspec.yaml.',
        defaultsTo: 'A new Flame game.',
      )
      ..addOption(
        'template',
        abbr: 't',
        help: 'The template to create the game from.',
        allowed: [for (final template in CreateTemplate.all) template.name],
        allowedHelp: {
          for (final template in CreateTemplate.all)
            template.name: template.description,
        },
        defaultsTo: CreateTemplate.basics.name,
      )
      ..addMultiOption(
        'platforms',
        help:
            'The platforms supported by the game, as a comma separated list, '
            'passed on to `flutter create`. Defaults to all of them.',
      )
      ..addMultiOption(
        'packages',
        help:
            'Additional Flame packages to add, for example flame_audio or '
            'flame_tiled.',
      )
      ..addOption(
        'flame-version',
        help:
            'The version constraint of the flame package, for example ^1.30.0. '
            'Defaults to the version the templates are written for.',
        defaultsTo: _flameConstraint,
      )
      ..addFlag(
        'skills',
        help:
            'Install the skills of the flame package, which teach AI coding '
            'agents how to build and play the game.',
        defaultsTo: true,
      )
      ..addMultiOption(
        'agents',
        help:
            'The AI coding agents to install the skills for, as a comma '
            'separated list. Use generic for agents that read .agents/skills, '
            'such as Codex and Antigravity.',
        allowed: [for (final agent in CodingAgent.values) agent.name],
        defaultsTo: [for (final agent in CodingAgent.defaults) agent.name],
      )
      ..addFlag(
        'overwrite',
        help: 'Overwrite the files of a game that already exists.',
      );
    addJsonFlag(argParser);
  }

  final ProcessStarter _startProcess = startProcess ?? Process.start;
  final StringSink _err = err ?? stderr;

  @override
  String get name => 'create';

  @override
  String get description =>
      'Create a new Flame game, like `flutter create` but with a game from a '
      'Flame template and the Flame packages set up.';

  @override
  String get invocation => 'flame create <output directory>';

  @override
  String get category => CommandCategories.creating;

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 1) {
      throw UsageException('Pass the output directory of the game.', usage);
    }
    final directory = Directory(
      p.normalize(p.join(workingDirectory.path, rest.single)),
    );
    final projectName =
        argResults!.option('project-name') ?? p.basename(directory.path);
    final nameError = validateProjectName(projectName);
    if (nameError != null) {
      throw UsageException(nameError, usage);
    }
    final org = argResults!.option('org')!;
    if (!RegExp(
      r'^[a-zA-Z_][a-zA-Z0-9_]*(\.[a-zA-Z_][a-zA-Z0-9_]*)*$',
    ).hasMatch(org)) {
      throw UsageException(
        '--org has to be in reverse domain name notation, like com.example.',
        usage,
      );
    }
    final installSkills = argResults!.flag('skills');
    if (!installSkills && argResults!.wasParsed('agents')) {
      throw UsageException(
        '--agents cannot be combined with --no-skills.',
        usage,
      );
    }
    final template = CreateTemplate.byName(argResults!.option('template')!)!;
    final overwrite = argResults!.flag('overwrite');
    if (!overwrite &&
        File(p.join(directory.path, 'pubspec.yaml')).existsSync()) {
      throw FlameCliException(
        '${directory.path} already contains a project. Pass --overwrite to '
        'replace its files.',
        exitCode: ExitCode.data,
      );
    }

    final platforms = argResults!.multiOption('platforms');
    final flutterCreateArguments = [
      'create',
      '--empty',
      '--no-pub',
      '--project-name',
      projectName,
      '--org',
      org,
      '--description',
      argResults!.option('description')!,
      if (platforms.isNotEmpty) '--platforms=${platforms.join(',')}',
      if (overwrite) '--overwrite',
      directory.path,
    ];
    await _flutter(flutterCreateArguments, 'create the Flutter project');

    _writeTemplate(template, directory, projectName);

    await _flutter(
      ['pub', 'remove', 'flutter_lints'],
      'remove flutter_lints',
      workingDirectory: directory,
      ignoreFailure: true,
    );
    final flameVersion = argResults!.option('flame-version')!;
    await _flutter(
      [
        'pub',
        'add',
        'flame@$flameVersion',
        'dev:flame_lint',
        if (template.hasTests) 'dev:flame_test@$_flameTestConstraint',
        ...argResults!.multiOption('packages'),
      ],
      'add the Flame packages',
      workingDirectory: directory,
    );

    final relative = p.relative(directory.path, from: workingDirectory.path);
    final skills = installSkills
        ? await _installSkills(directory, relative)
        : const <String>[];

    writeResult(
      {
        'name': projectName,
        'path': directory.absolute.path,
        'template': template.name,
        'skills': skills,
      },
      '\nCreated the Flame game $projectName in $relative from the '
      '${template.name} template.\n'
      '\n'
      'To run it:\n'
      '  cd $relative\n'
      '  flame run\n',
    );
    return ExitCode.success.code;
  }

  void _writeTemplate(
    CreateTemplate template,
    Directory directory,
    String projectName,
  ) {
    final files = {
      ...template.files,
      'analysis_options.yaml':
          'include: package:flame_lint/analysis_options.yaml\n',
    };
    // The instructions for agents are usually customized, so an existing file
    // is kept even with --overwrite.
    if (!File(p.join(directory.path, agentsFileName)).existsSync()) {
      files[agentsFileName] = agentsFileContents;
    }
    for (final entry in files.entries) {
      File(p.join(directory.path, entry.key))
        ..createSync(recursive: true)
        ..writeAsStringSync(entry.value.replaceAll('{{name}}', projectName));
    }
  }

  /// Installs the skills of the flame package for the chosen agents, and
  /// returns their directories relative to the project [directory].
  ///
  /// Prints a warning with the command to run later when it fails, for example
  /// because the chosen version of Flame has no skills.
  Future<List<String>> _installSkills(
    Directory directory,
    String relative,
  ) async {
    final agents = {
      for (final name in argResults!.multiOption('agents'))
        CodingAgent.values.byName(name),
    };
    final arguments = [
      'run',
      'skills@',
      'get',
      '--all',
      '--package',
      'flame',
      for (final agent in agents) ...['--agent', agent.name],
    ];

    String? error;
    try {
      final process = await startDart(
        _startProcess,
        arguments,
        workingDirectory: directory,
      );
      await forwardOutput(process, jsonOutput ? _err : out, _err);
      final exitCode = await process.exitCode;
      if (exitCode != 0) {
        error = 'the command failed with exit code $exitCode';
      }
    } on FlameCliException catch (exception) {
      error = exception.message;
    }

    final skills = [
      for (final agent in agents) ..._findSkills(directory, agent),
    ];
    // The skills command also exits with 0 when it didn't install anything.
    if (error == null &&
        agents.any((agent) => _findSkills(directory, agent).isEmpty)) {
      error = 'the resolved version of flame may not have any';
    }
    if (error != null) {
      _err.writeln(
        '\nThe skills for AI coding agents could not be installed: $error.\n'
        'The game works without them. To try again, run this in $relative:\n'
        '  dart ${arguments.join(' ')}',
      );
    }
    return skills;
  }

  List<String> _findSkills(Directory directory, CodingAgent agent) {
    final skills = Directory(p.join(directory.path, agent.skillsDirectory));
    if (!skills.existsSync()) {
      return const [];
    }
    return [
      for (final skill in skills.listSync().whereType<Directory>())
        if (p.basename(skill.path).startsWith('flame-') &&
            File(p.join(skill.path, 'SKILL.md')).existsSync())
          p.posix.join(agent.skillsDirectory, p.basename(skill.path)),
    ]..sort();
  }

  Future<void> _flutter(
    List<String> arguments,
    String purpose, {
    Directory? workingDirectory,
    bool ignoreFailure = false,
  }) async {
    final process = await startFlutter(
      _startProcess,
      arguments,
      workingDirectory: workingDirectory ?? this.workingDirectory,
    );
    await forwardOutput(process, jsonOutput ? _err : out, _err);
    final exitCode = await process.exitCode;
    if (exitCode != 0 && !ignoreFailure) {
      throw FlameCliException(
        '`flutter ${arguments.join(' ')}` failed with exit code $exitCode, '
        'so it was not possible to $purpose.',
      );
    }
  }
}

/// The version constraints of the Flame packages the templates are written
/// for, these have to be bumped together with the templates on breaking
/// releases.
const _flameConstraint = '^2.0.0-dev.0';
const _flameTestConstraint = '^3.0.0-dev.0';

const _dartKeywords = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'inout',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'native',
  'new',
  'null',
  'of',
  'on',
  'operator',
  'out',
  'part',
  'patch',
  'required',
  'rethrow',
  'return',
  'set',
  'show',
  'source',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'while',
  'with',
  'yield',
};

const _reservedNames = {
  'collection',
  'flame',
  'flame_lint',
  'flame_test',
  'flutter',
  'flutter_test',
  'meta',
  'test',
};

/// Returns why [name] cannot be the name of a game, or null if it can.
///
/// The rules are the ones of `flutter create`: a lowercase Dart identifier
/// that is not a keyword and does not clash with the packages a game depends
/// on.
String? validateProjectName(String name) {
  if (!RegExp(r'^[a-z_][a-z0-9_]*$').hasMatch(name) ||
      _dartKeywords.contains(name)) {
    final suggestion = name
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(RegExp('[^a-z0-9_]'), '');
    final suggestionIsValid =
        suggestion.isNotEmpty &&
        suggestion != name &&
        validateProjectName(suggestion) == null;
    return '"$name" is not a valid Dart package name'
        '${suggestionIsValid ? ', try "$suggestion" instead' : ''}. '
        'The name has to consist of lowercase letters, digits and '
        'underscores, cannot start with a digit and cannot be a reserved '
        'word. Pass --project-name to use a different name than the '
        'directory.';
  }
  if (_reservedNames.contains(name)) {
    return '"$name" cannot be the name of a game, it would clash with the '
        'package of that name that the game depends on.';
  }
  return null;
}
