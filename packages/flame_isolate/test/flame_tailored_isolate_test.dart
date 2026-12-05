import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_isolate/flame_tailored_isolate.dart';
import 'package:flame_test/flame_test.dart';
import 'package:test/test.dart';

class _TestGame() extends FlameGame with FlameTailoredIsolate<double, int>;

class _IsolateComponent()
    extends Component
    with FlameTailoredIsolate<double, int>;

mixin _RemoveRecorder on Component {
  bool onRemoveCalled = false;

  @override
  void onRemove() {
    onRemoveCalled = true;
    super.onRemove();
  }
}

class _RecordingIsolateComponent()
    extends Component
    with _RemoveRecorder, FlameTailoredIsolate<double, int>;

void main() {
  testWithGame<_TestGame>(
    'Test running isolateCompute on game',
    _TestGame.new,
    (game) async {
      final result = game.isolateCompute(_pow, 10);
      await expectLater(result, completion(100));
    },
  );
  testWithGame<_TestGame>(
    'Test running isolateComputeStream on game',
    _TestGame.new,
    (game) async {
      final result = game.isolateComputeStream(_messages, 10);
      await expectLater(result, emitsInOrder([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]));
    },
  );

  group('Test isolate in sub-component', () {
    testWithFlameGame(
      'Running isolateCompute in sub-component',
      (game) async {
        final isolateComponent = _IsolateComponent();
        game.add(isolateComponent);
        await game.ready();
        final result = isolateComponent.isolateCompute(_pow, 4);
        await expectLater(result, completion(16));
      },
    );

    testWithFlameGame(
      'Running isolateComputeStream in sub-component',
      (game) async {
        final isolateComponent = _IsolateComponent();
        game.add(isolateComponent);
        await game.ready();
        final result = isolateComponent.isolateComputeStream(_messages, 4);
        await expectLater(result, emitsInOrder([1, 2, 3, 4]));
      },
    );

    testWithFlameGame(
      'Running isolateCompute or isolateComputeStream after remove gives error',
      (game) async {
        final isolateComponent = _IsolateComponent();
        game.add(isolateComponent);
        await game.ready();

        final result = isolateComponent.isolateCompute(_pow, 4);
        await expectLater(result, completion(16));

        game.remove(isolateComponent);
        await game.ready();

        expect(
          () => isolateComponent.isolateCompute(_pow, 4),
          throwsA(
            isA<TypeError>().having(
              (error) => error.toString(),
              'Explicit non null assertion',
              'Null check operator used on a null value',
            ),
          ),
        );

        expect(
          () => isolateComponent.isolateComputeStream(_messages, 4),
          throwsA(
            isA<TypeError>().having(
              (error) => error.toString(),
              'Explicit non null assertion',
              'Null check operator used on a null value',
            ),
          ),
        );
      },
    );

    testWithFlameGame(
      'Removing the component calls onRemove of the earlier mixins',
      (game) async {
        final isolateComponent = _RecordingIsolateComponent();
        game.add(isolateComponent);
        await game.ready();

        // Wait for the isolate to be up before it is disposed again.
        await expectLater(
          isolateComponent.isolateCompute(_pow, 4),
          completion(16),
        );

        game.remove(isolateComponent);
        await game.ready();

        expect(isolateComponent.onRemoveCalled, isTrue);
      },
    );
  });
}

int _pow(double message) {
  return (message * message).toInt();
}

Stream<int> _messages(double amount) async* {
  for (var i = 1; i <= amount; i++) {
    yield i;
  }
}
