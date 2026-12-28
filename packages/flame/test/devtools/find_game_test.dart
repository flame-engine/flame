import 'package:flame/devtools.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The service keeps the last game, so this can't be together with tests that
  // create one.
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
