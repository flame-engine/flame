import 'dart:convert';
import 'dart:developer';
import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/component_inspector_connector.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';

ComponentInspectorConnector get _connector {
  return DevToolsService.instance.connectors
      .whereType<ComponentInspectorConnector>()
      .single;
}

class _VisibleComponent()
    extends PositionComponent
    with HasVisibility, HasPaint;

/// Records the text that it had every time it was rendered.
class _RecordingTextComponent({super.text}) extends TextComponent {
  final rendered = <String>[];

  @override
  void render(Canvas canvas) {
    rendered.add(text);
    super.render(canvas);
  }
}

Future<List<Map<String, dynamic>>> _sections(Component component) async {
  final response = await _connector.getSections({
    'id': '${component.hashCode}',
  });
  expect(response.errorCode, isNull);
  final result = json.decode(response.result!) as Map<String, dynamic>;
  return (result['sections'] as List).cast();
}

Future<Map<String, dynamic>> _property(
  Component component,
  String section,
  String property,
) async {
  final sections = await _sections(component);
  final properties = sections.firstWhere((s) => s['title'] == section);
  return (properties['properties'] as List)
      .cast<Map<String, dynamic>>()
      .singleWhere((p) => p['name'] == property);
}

Future<ServiceExtensionResponse> _set(
  Component component,
  String section,
  String property,
  String value, {
  bool? isBuiltIn = true,
}) {
  return _connector.setProperty({
    'id': '${component.hashCode}',
    'section': section,
    'property': property,
    'value': value,
    if (isBuiltIn != null) 'builtIn': '$isBuiltIn',
  });
}

void main() {
  group('Built-in inspectors', () {
    testWithFlameGame('only return the sections that apply, in order', (
      game,
    ) async {
      const positionTitles = ['Position', 'Size', 'Angle', 'Scale', 'Anchor'];
      final cases = {
        Component(): ['Priority'],
        PositionComponent(): ['Priority', ...positionTitles],
        TextComponent(): ['Priority', ...positionTitles, 'Text', 'Rendering'],
        _VisibleComponent(): ['Priority', ...positionTitles, 'Rendering'],
      };
      await game.world.ensureAddAll(cases.keys);

      for (final MapEntry(key: component, value: titles) in cases.entries) {
        final sections = await _sections(component);

        expect([for (final s in sections) s['title']], titles);
        for (final section in sections) {
          expect(section['builtIn'], isTrue);
          expect(section['error'], isNull);
          for (final property in section['properties'] as List) {
            expect((property as Map)['editable'], isTrue);
            expect(property['error'], isNull);
          }
        }
      }
    });

    testWithFlameGame('describe the fields', (game) async {
      final component = _VisibleComponent()
        ..size = Vector2(3, 4)
        ..scale = Vector2(1, 2)
        ..anchor = const Anchor(0.2, 0.3);
      await game.world.ensureAdd(component);

      final size = await _property(component, 'Size', 'size');
      expect(size['value'], [3.0, 4.0]);
      expect(size['xLabel'], 'Width');
      expect(size['yLabel'], 'Height');
      expect(size['xDescription'], startsWith('The width of'));
      expect(size['yDescription'], startsWith('The height of'));

      final scale = await _property(component, 'Scale', 'scale');
      expect(scale['value'], [1.0, 2.0]);
      expect(scale['step'], 0.01);

      final anchor = await _property(component, 'Anchor', 'anchor');
      expect(anchor['value'], 'Anchor(0.2, 0.3)');

      final opacity = await _property(component, 'Rendering', 'opacity');
      expect(opacity['step'], 0.01);
      expect(opacity['min'], 0.0);
      expect(opacity['max'], 1.0);
    });

    testWithFlameGame('set the values', (game) async {
      final component = _VisibleComponent()..position = Vector2(1, 2);
      await game.world.ensureAdd(component);

      for (final (section, property, value) in [
        ('Priority', 'priority', '7'),
        ('Position', 'position', '10,'),
        ('Size', 'size', '30,40'),
        ('Size', 'size', ',50'),
        ('Scale', 'scale', '-1,'),
        ('Anchor', 'anchor', 'center'),
        ('Rendering', 'isVisible', 'false'),
        ('Rendering', 'opacity', '0.25'),
      ]) {
        final response = await _set(component, section, property, value);
        expect(response.errorCode, isNull, reason: response.errorDetail);
      }

      expect(component.priority, 7);
      expect(component.position, Vector2(10, 2));
      expect(component.size, Vector2(30, 50));
      expect(component.scale, Vector2(-1, 1));
      expect(component.anchor, Anchor.center);
      expect(component.isVisible, isFalse);
      expect(component.opacity, closeTo(0.25, 0.01));
    });

    testWithFlameGame('show the angle in degrees without drift', (game) async {
      final component = PositionComponent();
      await game.world.ensureAdd(component);

      await _set(component, 'Angle', 'degrees', '90');
      expect(component.angle, closeTo(pi / 2, 1e-12));

      // The angle is normalized by the component, so this doesn't include the
      // values that it changes to another angle.
      for (var degrees = -179; degrees < 180; degrees++) {
        await _set(component, 'Angle', 'degrees', '$degrees');

        final property = await _property(component, 'Angle', 'degrees');
        expect(property['value'], degrees);
      }
    });

    testWithFlameGame('round the opacity and keep it from 0 to 1', (
      game,
    ) async {
      final component = _VisibleComponent();
      component.paint.color = const Color(0x40FFFFFF);
      await game.world.ensureAdd(component);

      final property = await _property(component, 'Rendering', 'opacity');
      expect(property['value'], 0.25);

      for (final value in ['-0.1', '1.1', 'NaN']) {
        final response = await _set(component, 'Rendering', 'opacity', value);
        expect(response.errorCode, ServiceExtensionResponse.invalidParams);
      }
      expect(component.opacity, closeTo(0.25, 0.01));
    });

    testWithFlameGame('redraw a text box right away while paused', (
      game,
    ) async {
      final component = TextBoxComponent(text: 'Hello');
      await game.world.ensureAdd(component);
      game.pauseEngine();
      final cache = component.cache;

      await _set(component, 'Text', 'text', '');

      expect(component.text, isEmpty);
      expect(component.cache, isNotNull);
      expect(component.cache, isNot(same(cache)));
    });

    testWidgets('render the new text while the game is paused', (
      tester,
    ) async {
      final game = FlameGame();
      final component = _RecordingTextComponent(text: 'Hello');
      game.world.add(component);
      await tester.pumpWidget(GameWidget(game: game));
      await tester.pump();
      game.pauseEngine();
      await tester.pump();
      component.rendered.clear();

      await _set(component, 'Text', 'text', 'Bye');
      await tester.pump();

      expect(component.rendered, ['Bye']);
    });

    testWithFlameGame(
      'do not affect a registered section with the same title',
      (
        game,
      ) async {
        var tile = 3;
        InspectorSection inspectTile(Component _) => InspectorSection(
          title: 'Position',
          properties: [
            IntProperty(
              'position',
              get: () => tile,
              set: (value) => tile = value,
            ),
          ],
        );
        DevToolsService.instance.registerInspector(inspectTile);
        addTearDown(
          () => DevToolsService.instance.unregisterInspector(inspectTile),
        );
        final component = PositionComponent(position: Vector2(1, 2));
        await game.world.ensureAdd(component);

        final sections = await _sections(component);
        expect(
          sections
              .where((s) => s['title'] == 'Position')
              .map((s) => s['error']),
          [null, null],
        );
        expect(sections[1]['builtIn'], isTrue);
        expect(sections.last, {
          'title': 'Position',
          'properties': [
            {'name': 'position', 'type': 'int', 'value': 3, 'editable': true},
          ],
        });

        await _set(component, 'Position', 'position', '4', isBuiltIn: null);
        expect(tile, 4);
        expect(component.position, Vector2(1, 2));

        await _set(component, 'Position', 'position', '5,6');
        expect(tile, 4);
        expect(component.position, Vector2(5, 6));
      },
    );

    testWithFlameGame('are only found when they are asked for', (game) async {
      final component = Component();
      await game.world.ensureAdd(component);
      final id = component.hashCode;

      final registered = await _set(
        component,
        'Priority',
        'priority',
        '1',
        isBuiltIn: null,
      );
      final builtIn = await _set(component, 'Text', 'text', 'Hello');

      expect(
        registered.errorDetail,
        'The component with id $id has no section: Priority',
      );
      expect(
        builtIn.errorDetail,
        'The component with id $id has no built-in section: Text',
      );
    });
  });
}
