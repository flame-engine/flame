import 'package:flame_studio/app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group(AppTheme, () {
    test('light and dark are compact', () {
      expect(AppTheme.light.visualDensity, equals(VisualDensity.compact));
      expect(AppTheme.dark.visualDensity, equals(VisualDensity.compact));
    });

    test('light and dark always show the scrollbars', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        expect(theme.scrollbarTheme.thumbVisibility?.resolve({}), isTrue);
      }
    });

    test('dark is dark', () {
      expect(AppTheme.light.brightness, equals(Brightness.light));
      expect(AppTheme.dark.brightness, equals(Brightness.dark));
    });
  });
}
