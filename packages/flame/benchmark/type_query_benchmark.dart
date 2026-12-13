import 'dart:collection';

import 'package:benchmark_harness/benchmark_harness.dart';
import 'package:flame/components.dart';
import 'package:flame/game.dart';

import 'common.dart';

const _dt = 1.0 / 60;

/// Builds [amount] components, of which one in fifty is a `_RareComponent`,
/// about one in five is a `_MarkedComponent`, and the rest are
/// `_PlainComponent`s.
List<Component> _mixedComponents(int amount) {
  return List.generate(amount, (i) {
    if (i % 50 == 0) {
      return _RareComponent();
    }
    return i % 5 == 0 ? _MarkedComponent() : _PlainComponent();
  });
}

/// Which query caches are registered on the container that
/// [TypeQueryChurnBenchmark] churns.
enum QueryRegistrations(final String label) {
  none('no registered queries, whereType scan'),
  marked('1 registered query, matches 1 in 5'),
  markedAndRare('2 registered queries, second matches 1 in 50'),
  markedAndPlain('2 registered queries, second matches 4 in 5');

  void applyTo(ComponentList children) {
    if (this != none) {
      children.register<_MarkedComponent>();
    }
    if (this == markedAndRare) {
      children.register<_RareComponent>();
    }
    if (this == markedAndPlain) {
      children.register<_PlainComponent>();
    }
  }
}

/// Measures the per-type query caches of the children container
/// (`children.register<T>()` / `children.query<T>()`), which Flame uses
/// internally for hitboxes (`GestureHitboxes`), post-processing
/// (`CameraComponent`), and layout (`LinearLayoutComponent`).
///
/// Every add and remove has to update all registered caches, so this benchmark
/// churns a mixed-type population while reading one query per tick. The
/// [registrations] variants separate the costs that drive cache maintenance:
///  - [QueryRegistrations.marked] against [QueryRegistrations.markedAndRare]:
///    one more cache that almost never matches, which only adds a type check
///    per add and remove;
///  - [QueryRegistrations.markedAndRare] against
///    [QueryRegistrations.markedAndPlain]: the same number of caches, but the
///    second one holds most of the container, so the cost of updating a large
///    cache dominates;
///  - [QueryRegistrations.none] against [QueryRegistrations.marked]: cache
///    maintenance on every structural change against a `whereType` scan on
///    every read.
class TypeQueryChurnBenchmark(final QueryRegistrations registrations)
    extends AsyncBenchmarkBase {
  static const _amountStatic = 1000;
  static const _batchSize = 50;
  static const _liveBatches = 5;
  static const _amountTicks = 60;

  late final FlameGame _game;
  final Queue<List<Component>> _batches = Queue();

  this : super('Type-query churn (${registrations.label})');

  static Future<void> main() async {
    for (final registrations in QueryRegistrations.values) {
      await TypeQueryChurnBenchmark(registrations).report();
    }
  }

  @override
  Future<void> setup() async {
    _game = FlameGame();
    await mountGame(_game);
    registrations.applyTo(_game.world.children);
    _game.world.addAll(_mixedComponents(_amountStatic));
    for (var i = 0; i < _liveBatches; i++) {
      final batch = _mixedComponents(_batchSize);
      _batches.addLast(batch);
      _game.world.addAll(batch);
    }
    await _game.ready();
  }

  @override
  Future<void> run() async {
    final children = _game.world.children;
    var visited = 0;
    for (var i = 0; i < _amountTicks; i++) {
      _game.world.removeAll(_batches.removeFirst());
      final batch = _mixedComponents(_batchSize);
      _batches.addLast(batch);
      _game.world.addAll(batch);
      // whereType<T>() answers from the cache when T is registered, and scans
      // the backing list otherwise.
      for (final marked in children.whereType<_MarkedComponent>()) {
        visited += marked.marker;
      }
      _game.update(_dt);
    }
    assert(visited > 0);
  }
}

/// Measures the read side of the query caches in isolation: repeated reads of
/// every `_MarkedComponent` in a static container of [amountChildren]
/// children.
///
/// The [cached] variant registers the type, so the read returns the maintained
/// cache; the other variant scans the whole backing list. The gap is what a
/// cache buys, to weigh against the maintenance cost measured by
/// [TypeQueryChurnBenchmark]. It is measured both for a large container and
/// for the handful of children that a query such as
/// `GestureHitboxes.hitboxes` typically runs over.
class TypeQueryReadBenchmark({
  required final int amountChildren,
  required final bool cached,
}) extends AsyncBenchmarkBase {
  static const _amountReads = 500;

  late final FlameGame _game;
  late final Component _parent;

  this
    : super(
        'Type-query read ($amountChildren children, '
        '${cached ? 'cached query' : 'whereType scan'})',
      );

  static Future<void> main() async {
    for (final amountChildren in [1000, 16]) {
      for (final cached in [false, true]) {
        await TypeQueryReadBenchmark(
          amountChildren: amountChildren,
          cached: cached,
        ).report();
      }
    }
  }

  @override
  Future<void> setup() async {
    _game = FlameGame();
    await mountGame(_game);
    _parent = Component();
    _game.world.add(_parent);
    await _game.ready();
    if (cached) {
      _parent.children.register<_MarkedComponent>();
    }
    _parent.addAll(_mixedComponents(amountChildren));
    await _game.ready();
  }

  @override
  Future<void> run() async {
    final children = _parent.children;
    var visited = 0;
    for (var i = 0; i < _amountReads; i++) {
      for (final marked in children.whereType<_MarkedComponent>()) {
        visited += marked.marker;
      }
    }
    assert(visited > 0);
  }
}

class _MarkedComponent() extends Component {
  final int marker = 1;
}

class _PlainComponent() extends Component;

class _RareComponent() extends Component;

Future<void> main() async {
  await TypeQueryChurnBenchmark.main();
  await TypeQueryReadBenchmark.main();
}
