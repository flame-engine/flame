// The service keeps the last game, so this needs a process without other tests
// that create one. The tag keeps `very_good test` from bundling the file with
// the other tests.
@Tags(['skip_very_good_optimization'])
library;

import 'package:flame/devtools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('says that there is no game yet, also when one is selected', () {
    final service = DevToolsService.instance;
    expect(service.games, isEmpty);
    for (final selector in [null, 'MyGame', '1']) {
      final (:game, :error) = service.findGame(selector);
      expect(game, isNull);
      expect(error, 'No FlameGame has been created yet.');
    }
  });
}
