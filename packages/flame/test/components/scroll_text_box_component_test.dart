import 'package:flame/components.dart';
import 'package:flame/text.dart';
import 'package:flame_test/flame_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

void main() {
  group('ScrollTextBoxComponent', () {
    testWithFlameGame(
      'onComplete is called when no scrolling is required',
      (game) async {
        final onComplete = _MockOnCompleteCallback();

        when(onComplete.call).thenReturn(null);

        final component = ScrollTextBoxComponent(
          size: Vector2(200, 100),
          text: 'Short text',
          onComplete: onComplete.call,
        );
        await game.ensureAdd(component);

        game.update(0.1);

        verify(onComplete.call).called(1);
      },
    );

    testWithFlameGame(
      'onComplete is called when scrolling is required',
      (game) async {
        final onComplete = _MockOnCompleteCallback();

        when(onComplete.call).thenReturn(null);

        final component = ScrollTextBoxComponent(
          size: Vector2(200, 100),
          text: '''Long text that will definitely require scrolling to be 
fully visible in the given size of the ScrollTextBoxComponent.''',
          onComplete: onComplete.call,
        );
        await game.ensureAdd(component);

        game.update(0.1);

        verify(onComplete.call).called(1);
      },
    );

    testWithFlameGame(
      'Text position moves to <0 when scrolled',
      (game) async {
        final scrollComponent = ScrollTextBoxComponent(
          size: Vector2(50, 50),
          text: '''This is a test text that is long enough to require scrolling 
to see the entire content. It should test whether the scrolling 
functionality properly adjusts the text position.''',
          onComplete: () {},
        );

        expect(scrollComponent.children.length, greaterThan(0));
        expect(scrollComponent.children.first, isA<ClipComponent>());
        final clipCmp = scrollComponent.children.first as ClipComponent;

        expect(clipCmp.children.length, greaterThan(0));
        expect(clipCmp.children.first, isA<PositionComponent>());
        final innerScrollComponent =
            clipCmp.children.first as PositionComponent;

        expect(innerScrollComponent.position.y, equals(0));
        await game.ensureAdd(scrollComponent);

        expect(innerScrollComponent.position.y, lessThan(0));
      },
    );

    testWithFlameGame('Text notifies if a new line is added', (game) async {
      var newLineCount = 0;
      final scrollComponent = ScrollTextBoxComponent(
        size: Vector2(50, 50),
        text: '''This 
test
has
five
lines.''',
        textRenderer: TextPaint(
          style: const TextStyle(
            fontSize: 8,
            fontFamily: 'monospace',
          ),
        ),
      );
      expect(scrollComponent.newLineNotifier.value, equals(0));

      scrollComponent.newLineNotifier.addListener(() {
        newLineCount++;
      });
      await game.ensureAdd(scrollComponent);
      expect(newLineCount, equals(5));
    });

    testWithFlameGame('respects maxLines', (game) async {
      final component = ScrollTextBoxComponent(
        size: Vector2(100, 200),
        text: 'The quick brown fox jumps over the lazy dog.',
        boxConfig: const TextBoxConfig(maxLines: 2),
      );
      await game.ensureAdd(component);
      await game.ready();

      final inner = component
          .descendants()
          .whereType<TextBoxComponent>()
          .single;
      expect(inner.lines.length, 2);
    });

    testWithFlameGame('applies scale once', (game) async {
      final component = ScrollTextBoxComponent(
        size: Vector2(200, 100),
        text: 'Short text',
        scale: Vector2.all(2),
      );
      await game.ensureAdd(component);
      await game.ready();

      final inner = component
          .descendants()
          .whereType<TextBoxComponent>()
          .single;
      expect(inner.absoluteScale, Vector2.all(2));
    });
  });
}

class _MockOnCompleteCallback() extends Mock {
  void call();
}
