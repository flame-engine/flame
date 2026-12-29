import 'dart:io';

import 'package:flame_cli/flame_cli.dart';

Future<void> main(List<String> arguments) async {
  final code = await FlameCommandRunner(input: stdin).run(arguments);
  try {
    await stdout.flush();
    await stderr.flush();
  } on Object {
    // Nothing reads the output anymore.
  }
  // A connection to an app that doesn't answer would keep the process alive.
  exit(code);
}
