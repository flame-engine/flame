import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:flame_cli/src/command_categories.dart';
import 'package:flame_cli/src/flame_cli_exception.dart';
import 'package:flame_cli/src/image_diff.dart';
import 'package:flame_cli/src/json_output.dart';
import 'package:flame_cli/src/positional_arguments.dart';
import 'package:image/image.dart' as img;
import 'package:io/io.dart';
import 'package:path/path.dart' as p;

/// Compares two PNG images, for example two snapshots.
class DiffCommand(
  @override final StringSink out,
  final Directory workingDirectory,
) extends Command<int> with JsonOutput implements TakesPositionalArguments {
  this {
    argParser
      ..addOption(
        'output',
        abbr: 'o',
        help:
            'Write an image that highlights the differing pixels in red on '
            'top of a dimmed version of the second image.',
      )
      ..addOption(
        'threshold',
        abbr: 't',
        help:
            'How much a color channel may differ (0 to 255) before a pixel '
            'counts as different.',
        defaultsTo: '0',
      )
      ..addFlag(
        'exit-code',
        negatable: false,
        help: 'Exit with 1 when the images differ, like `git diff`.',
      );
    addJsonFlag(argParser);
  }

  @override
  String get name => 'diff';

  @override
  String get category => CommandCategories.observing;

  @override
  String get description =>
      'Compare two PNG images and report how much and where they differ.';

  @override
  String get invocation => 'flame diff <before.png> <after.png>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.length != 2) {
      throw UsageException('Pass two PNG files to compare.', usage);
    }
    final threshold = int.tryParse(argResults!.option('threshold')!);
    if (threshold == null || threshold < 0 || threshold > 255) {
      throw UsageException(
        '--threshold has to be an integer between 0 and 255.',
        usage,
      );
    }

    final before = _readImage(rest[0]);
    final after = _readImage(rest[1]);
    if (before.width != after.width || before.height != after.height) {
      throw FlameCliException(
        'The images have different sizes: ${before.width}x${before.height} '
        'and ${after.width}x${after.height}.',
        exitCode: ExitCode.data,
      );
    }

    final result = diffImages(before, after, threshold: threshold);
    final output = argResults!.option('output');
    final file = output == null
        ? null
        : File(p.join(workingDirectory.path, output));
    if (file != null) {
      try {
        await file.writeAsBytes(img.encodePng(result.image));
      } on FileSystemException catch (error, stackTrace) {
        Error.throwWithStackTrace(
          FlameCliException(
            'Could not write the diff image to ${file.path}: '
            '${error.osError?.message ?? error.message}',
            exitCode: ExitCode.cantCreate,
          ),
          stackTrace,
        );
      }
    }

    final bounds = result.bounds;
    writeResult(
      {
        'identical': result.differingPixels == 0,
        'differingPixels': result.differingPixels,
        'totalPixels': result.totalPixels,
        'percentage': result.percentage,
        'bounds': bounds == null
            ? null
            : {
                'left': bounds.left,
                'top': bounds.top,
                'width': bounds.width,
                'height': bounds.height,
              },
        'output': file?.absolute.path,
      },
      [result.summary, ?file?.absolute.path].join('\n'),
    );

    if (argResults!.flag('exit-code') && result.differingPixels > 0) {
      return 1;
    }
    return ExitCode.success.code;
  }

  img.Image _readImage(String path) {
    final file = File(p.join(workingDirectory.path, path));
    final img.Image? image;
    try {
      image = img.decodePng(file.readAsBytesSync());
    } on FileSystemException catch (error, stackTrace) {
      Error.throwWithStackTrace(
        FlameCliException(
          'Could not read ${file.path}: '
          '${error.osError?.message ?? error.message}',
          exitCode: ExitCode.data,
        ),
        stackTrace,
      );
    }
    if (image == null) {
      throw FlameCliException(
        '${file.path} is not a PNG image.',
        exitCode: ExitCode.data,
      );
    }
    return image;
  }
}
