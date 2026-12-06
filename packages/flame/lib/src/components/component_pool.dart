import 'package:flame/components.dart';

/// A pool for managing reusable components.
///
/// This class allows you to efficiently reuse components, reducing the overhead
/// of creating and destroying them frequently. The pool automatically returns
/// components synchronously when they are detached from their parent.
///
/// Example usage:
/// ```dart
/// final bulletPool = ComponentPool<MyBullet>(
///   factory: () => MyBullet(),
///   maxSize: 50,
///   initialSize: 10,
/// );
///
/// // Acquire a bullet from the pool
/// final bullet = bulletPool.acquire();
/// // Configure the bullet as needed
/// bullet.position = Vector2(10, 20);
/// bullet.velocity = Vector2(100, 0);
/// // Add it to the game
/// game.add(bullet);
///
/// // Later, when the bullet should be destroyed:
/// bullet.removeFromParent(); // Automatically returns to pool
/// ```
///
/// The pool automatically returns components when they are detached from their
/// parent, so you don't need to manually release them in normal usage. Simply
/// call [Component.removeFromParent] when the component should be destroyed,
/// and it will be returned synchronously to the pool for reuse. If you acquire
/// a component and decide not to add it to the component tree, call [release]
/// to return it to the pool.
class ComponentPool<T extends Component>({
  required final T Function() _factory,

  /// The maximum number of components that can be stored in the pool. If the
  /// pool reaches this limit, additional components released back to the pool
  /// will be discarded.
  final int maxSize = 100,
  int initialSize = 0,
}) {
  static final _activePools = Expando<ComponentPool<Component>>();

  final List<T> _available = [];

  /// Creates a new component pool with the specified factory, maximum size, and
  /// initial size. The [_factory] is a function that creates new instances of
  /// the component type. The [maxSize] parameter limits the number of
  /// components that can be stored in the pool, while the [initialSize]
  /// parameter determines how many components are created initially.
  ///
  /// If the [initialSize] exceeds the [maxSize], only [maxSize] components
  /// will be created and added to the pool.
  this
    : assert(maxSize >= 0, 'maxSize must be non-negative'),
      assert(initialSize >= 0, 'initialSize must be non-negative') {
    for (var i = 0; i < initialSize && i < maxSize; i++) {
      _available.add(_factory());
    }
  }

  /// The number of components currently available in the pool for acquisition.
  ///
  /// This does not include components that are currently in use (i.e., those
  /// that have been acquired but not yet returned to the pool). It only counts
  /// the components that are ready to be acquired.
  int get availableCount => _available.length;

  /// Acquires a component from the pool. If the pool is empty, a new component
  /// is created using the factory function. Otherwise, the last available
  /// component is removed from the pool and returned.
  ///
  /// A detach callback is automatically attached that synchronously returns the
  /// component to the pool when it is detached from its parent (including when
  /// removed before mounting). Moving the component to another parent or
  /// removing an ancestor does not release it.
  ///
  /// Just call [Component.removeFromParent] when done with the component, or
  /// call [release] if the component was never added to the tree.
  T acquire() {
    final component = _available.isEmpty ? _factory() : _available.removeLast();
    _activePools[component] = this;
    component.setOnDetach(() => _release(component));
    return component;
  }

  /// Manually returns an acquired [component] to the pool.
  ///
  /// Use this if a component was acquired via [acquire] and will not be added
  /// to the component tree. The component must not be attached to any parent
  /// and must currently be acquired from this pool.
  void release(T component) {
    assert(
      component.parent == null,
      'Cannot release a component that is still attached to a parent.',
    );
    assert(
      identical(_activePools[component], this),
      'Cannot release a component that is not currently acquired from this '
      'pool.',
    );
    component.setOnDetach(null);
    _release(component);
  }

  /// Returns a component to the pool.
  ///
  /// The component is only added back to the pool if it is currently acquired
  /// from this pool and the pool has not reached its [maxSize].
  void _release(T component) {
    if (!identical(_activePools[component], this)) {
      return;
    }
    _activePools[component] = null;
    if (_available.length < maxSize) {
      _available.add(component);
    }
  }

  /// Clears all available components from the pool. This can be useful if you
  /// want to free up memory or reset the pool state.
  ///
  /// Note: This does not affect components that are currently in use.
  void clear() {
    _available.clear();
  }
}
