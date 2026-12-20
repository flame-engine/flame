/// An AI coding agent, or a group of them that share a directory, that
/// `flame create` can install the skills of Flame for.
///
/// The [name] is the `--agent` value of the
/// [skills](https://pub.dev/packages/skills) package, and the
/// [skillsDirectory] is where it installs the skills, relative to the project
/// directory.
enum CodingAgent(final String skillsDirectory) {
  claude('.claude/skills'),
  cline('.cline/skills'),
  copilot('.github/skills'),
  cursor('.cursor/skills'),
  opencode('.opencode/skills'),
  generic('.agents/skills');

  /// The agents that the skills are installed for by default.
  static const defaults = [claude, generic];
}

/// The name of the file with instructions for AI coding agents that
/// `flame create` writes to the project directory.
const agentsFileName = 'AGENTS.md';

/// The contents of the [agentsFileName] file, where `{{name}}` is replaced
/// with the project name.
const agentsFileContents = '''
# {{name}}

A game made with the [Flame](https://flame-engine.org) game engine.


## Skills

Read the `flame-best-practices` skill before writing code, and the `flame-cli` skill before running
the game. If they are not installed, or after upgrading Flame, install them with:

```shell
dart run skills@ get --all -p flame --agent <your agent>
```


## Seeing and playing the game

Use the `flame` command to check changes in the running game. Install it with
`dart pub global activate flame_cli` if it is missing.

1. Start the game in the background, and retry `flame status` until it succeeds. If it doesn't,
   read `run.log`:

   ```shell
   flame run -d <device> < /dev/null > run.log 2>&1 &
   flame status
   ```

2. Look at it, and read the image at the path that is printed:

   ```shell
   flame pause
   flame snapshot --annotate --max-size 1024 --json
   ```

3. Find the ids of the components, and inspect one of them:

   ```shell
   flame tree --json
   flame inspect <id>
   ```

4. Play it, and wait for the result instead of sleeping:

   ```shell
   flame resume
   flame input tap --component <id>
   flame input key space
   flame wait component <type> --timeout 5
   ```

5. Apply code changes with `flame reload --merge`, or start over with `flame restart`. The
   component ids change on a restart.
6. Run `flame stop` when you are done.

Pass `--json` to get results and errors as JSON, and check the exit codes. Run `flame --help` for
all the commands.


## Before finishing

Run `dart format .`, `flutter analyze` and, when there are tests, `flutter test`.
''';
