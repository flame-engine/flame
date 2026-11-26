import 'package:flame_navigation/flame_navigation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NavigationDebug', () {
    test('draws the default flags unless told otherwise', () {
      final debug = NavigationDebug();
      expect(debug.flags, NavigationDebug.defaultFlags);
      expect(debug.has(NavigationDebugFlag.blocked), isTrue);
      expect(debug.has(NavigationDebugFlag.grid), isFalse);

      final custom = NavigationDebug(flags: {NavigationDebugFlag.grid});
      expect(custom.has(NavigationDebugFlag.grid), isTrue);
      expect(custom.has(NavigationDebugFlag.blocked), isFalse);
    });

    test('has every flag in all the flags', () {
      expect(NavigationDebug.allFlags, NavigationDebugFlag.values.toSet());
    });

    test('keeps its own copy of the flags', () {
      final flags = {NavigationDebugFlag.bounds};
      final debug = NavigationDebug(flags: flags);
      flags.add(NavigationDebugFlag.grid);
      expect(debug.has(NavigationDebugFlag.grid), isFalse);

      // The flags can be changed afterwards, even the default ones.
      final defaults = NavigationDebug()..flags.add(NavigationDebugFlag.grid);
      expect(defaults.has(NavigationDebugFlag.grid), isTrue);
      expect(
        NavigationDebug.defaultFlags,
        isNot(contains(NavigationDebugFlag.grid)),
      );
    });

    test('gives each area a different color', () {
      final debug = NavigationDebug();
      final colors = {
        for (var area = 0; area < NavigationArea.count; area++)
          debug.areaColor(area),
      };
      expect(colors, hasLength(NavigationArea.count));
      for (final color in colors) {
        // See-through, so the world can be seen under the areas.
        expect(color.a, lessThan(1));
      }
    });
  });
}
