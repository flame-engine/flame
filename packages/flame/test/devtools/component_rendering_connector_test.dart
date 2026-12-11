import 'dart:convert';
import 'dart:developer';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/component_rendering_connector.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

ComponentRenderingConnector get _connector {
  return DevToolsService.instance.connectors
      .whereType<ComponentRenderingConnector>()
      .single;
}

class _VisibilityComponent() extends PositionComponent with HasVisibility;

class _PaintComponent() extends PositionComponent with HasPaint;

/// Counts how many times it was rendered.
class _RecordingComponent() extends PositionComponent with HasVisibility {
  int renderCount = 0;

  @override
  void render(Canvas canvas) {
    renderCount++;
  }
}

void main() {
  group('ComponentRenderingConnector', () {
    testWithFlameGame('hides and shows a component', (game) async {
      final component = _VisibilityComponent();
      await game.world.ensureAdd(component);

      final response = await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'isVisible',
        'value': 'false',
      });

      expect(response.errorCode, isNull);
      expect(json.decode(response.result!), {
        'id': component.hashCode,
        'attribute': 'isVisible',
        'value': 'false',
      });
      expect(component.isVisible, isFalse);

      await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'isVisible',
        'value': 'true',
      });

      expect(component.isVisible, isTrue);
    });

    testWithFlameGame('sets the opacity', (game) async {
      final component = _PaintComponent();
      await game.world.ensureAdd(component);

      final response = await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'opacity',
        'value': '0.25',
      });

      expect(response.errorCode, isNull);
      expect(component.opacity, closeTo(0.25, 0.01));
    });

    testWithFlameGame('accepts an opacity of 0 and 1', (game) async {
      final component = _PaintComponent();
      await game.world.ensureAdd(component);

      for (final opacity in [0.0, 1.0]) {
        final response = await _connector.setRendering({
          'id': '${component.hashCode}',
          'attribute': 'opacity',
          'value': '$opacity',
        });

        expect(response.errorCode, isNull);
        expect(component.opacity, opacity);
      }
    });

    testWithFlameGame('rejects an opacity outside of 0 to 1', (game) async {
      final component = _PaintComponent()..opacity = 0.5;
      await game.world.ensureAdd(component);

      for (final value in ['-0.1', '1.5', 'NaN', 'abc', '']) {
        final response = await _connector.setRendering({
          'id': '${component.hashCode}',
          'attribute': 'opacity',
          'value': value,
        });

        expect(response.errorCode, ServiceExtensionResponse.invalidParams);
        expect(
          response.errorDetail,
          'Invalid value for opacity, expected a number from 0 to 1: $value',
        );
      }
      expect(component.opacity, closeTo(0.5, 0.01));
    });

    testWithFlameGame('rejects a visibility that is not a boolean', (
      game,
    ) async {
      final component = _VisibilityComponent();
      await game.world.ensureAdd(component);

      final response = await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'isVisible',
        'value': 'yes',
      });

      expect(response.errorCode, ServiceExtensionResponse.invalidParams);
      expect(
        response.errorDetail,
        'Invalid value for isVisible, expected true or false: yes',
      );
      expect(component.isVisible, isTrue);
    });

    testWithFlameGame('responds with an error for a component without the '
        'mixin', (game) async {
      final component = PositionComponent();
      await game.world.ensureAdd(component);
      final id = component.hashCode;

      final visibility = await _connector.setRendering({
        'id': '$id',
        'attribute': 'isVisible',
        'value': 'false',
      });
      final opacity = await _connector.setRendering({
        'id': '$id',
        'attribute': 'opacity',
        'value': '0.5',
      });

      expect(visibility.errorCode, ServiceExtensionResponse.invalidParams);
      expect(
        visibility.errorDetail,
        'The component with id $id does not have HasVisibility.',
      );
      expect(opacity.errorCode, ServiceExtensionResponse.invalidParams);
      expect(
        opacity.errorDetail,
        'The component with id $id does not have HasPaint.',
      );
    });

    testWithFlameGame('responds with an error for an unknown attribute or '
        'component', (game) async {
      final component = _PaintComponent();
      await game.world.ensureAdd(component);

      final attribute = await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'color',
        'value': '0.5',
      });
      final missing = await _connector.setRendering({
        'id': '-1',
        'attribute': 'opacity',
        'value': '0.5',
      });

      expect(attribute.errorCode, ServiceExtensionResponse.invalidParams);
      expect(attribute.errorDetail, 'Invalid attribute: color');
      expect(missing.errorCode, ServiceExtensionResponse.invalidParams);
      expect(missing.errorDetail, 'No component found with id: -1');
    });

    testWidgets('repaints the game while it is paused', (tester) async {
      final game = FlameGame();
      final component = _RecordingComponent();
      game.world.add(component);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      game.pauseEngine();
      await tester.pump();

      await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'isVisible',
        'value': 'false',
      });
      await _connector.setRendering({
        'id': '${component.hashCode}',
        'attribute': 'isVisible',
        'value': 'true',
      });
      component.renderCount = 0;
      await tester.pump();

      expect(component.renderCount, 1);
    });
  });
}
