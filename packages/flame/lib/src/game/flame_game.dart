import 'dart:async';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/src/components/core/component.dart';
import 'package:flame/src/devtools/connectors/hot_reload_connector.dart';
import 'package:flame/src/devtools/dev_tools_service.dart';
import 'package:flame/src/effects/provider_interfaces.dart';
import 'package:flame/src/game/game.dart';
import 'package:flame/src/game/game_render_box.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
// TODO(spydon): Remove this import when flutter version is updated to 3.35.0
// ignore: unnecessary_import
import 'package:meta/meta.dart';

/// This is a more complete and opinionated implementation of [Game].
///
/// [FlameGame] can be extended to add your game logic, or you can keep the
/// logic in child [Component]s.
///
/// This is the recommended base class to use for most games made with Flame.
/// It is based on the Flame Component System (also known as FCS).
///
/// The type parameter [W] allows you to specify a custom [World] subclass so
/// that the [world] getter returns your specific type without casting. For
/// example:
///
/// ```dart
/// class MyWorld extends World {
///   int score = 0;
/// }
///
/// class MyGame extends FlameGame<MyWorld> {
///   MyGame() : super(world: MyWorld());
/// }
/// ```
///
/// When [W] is specified, a matching world instance **must** be passed to the
/// constructor; otherwise, a runtime assertion error is thrown.
class FlameGame<W extends World>({
  super.children,
  W? world,
  CameraComponent? camera,
}) extends ComponentTreeRoot
    with Game, CustomTraversal
    implements ReadOnlySizeProvider {
  this
    : assert(
        world != null || W == World,
        'The generics type $W does not conform to the type of '
        '${world?.runtimeType ?? 'World'}.',
      ) {
    assert(
      Component.staticGameInstance == null,
      '$this instantiated, while another game ${Component.staticGameInstance} '
      'declares itself to be a singleton',
    );

    if (kDebugMode && !HotReloadConnector.isBuildingShadow) {
      DevToolsService.instance.onGameCreated(this);
    }

    _camera.world = _world;
    add(_camera);
    add(_world);
  }

  /// Whether this game is a copy that `flame reload --merge` builds, to find
  /// out which components and values the code declares.
  ///
  /// Such a copy is loaded and mounted, but it is never shown and never
  /// updated. Check this in [onLoad] and [onMount] to skip side effects that
  /// should only happen in the real game, such as playing music.
  bool get isHotReloadShadow =>
      _isHotReloadShadow || HotReloadConnector.isBuildingShadow;
  bool _isHotReloadShadow = false;

  @internal
  void markAsHotReloadShadow() => _isHotReloadShadow = true;

  /// The [World] that the [camera] is rendering.
  /// Inside of this world is where most of your components should be added.
  ///
  /// You don't have to add the world to the tree after setting it here, it is
  /// done automatically.
  W get world => _world;
  set world(W newWorld) {
    if (newWorld == _world) {
      return;
    }
    _world.removeFromParent();
    camera.world = newWorld;
    _world = newWorld;
    if (_world.parent == null) {
      add(_world);
    }
  }

  W _world = world ?? World() as W;

  /// The component that is responsible for rendering your [world].
  ///
  /// In this component you can set different viewports, viewfinders, follow
  /// components, set bounds for where the camera can move etc.
  ///
  /// You don't have to add the CameraComponent to the tree after setting it
  /// here, it is done automatically.
  ///
  /// When setting the camera, if it doesn't already have a world it will be
  /// set to match the game's world.
  CameraComponent get camera => _camera;
  set camera(CameraComponent newCameraComponent) {
    _camera.removeFromParent();
    _camera = newCameraComponent;
    if (_camera.parent == null) {
      add(_camera);
    }
    _camera.world ??= world;
  }

  CameraComponent _camera = camera ?? CameraComponent();

  @internal
  late final List<ComponentsNotifier> notifiers = [];

  /// This is overwritten to consider the viewport transformation.
  ///
  /// Which means that this is the logical size of the game screen area as
  /// exposed to the canvas after viewport transformations.
  ///
  /// This does not match the Flutter widget size; for that see [canvasSize].
  @override
  Vector2 get size => camera.viewport.virtualSize;

  @override
  @internal
  FutureOr<void> load() async {
    await super.load();
    setLoaded();
  }

  @override
  @internal
  void mount() {
    super.mount();
    if (_pausedBecauseBackgrounded) {
      resumeEngine();
    }
    setMounted();
  }

  @override
  @internal
  void finalizeRemoval() {
    super.finalizeRemoval();
    setRemoved();
  }

  @override
  @mustCallSuper
  void attach(PipelineOwner owner, GameRenderBox gameRenderBox) {
    super.attach(owner, gameRenderBox);
    if (kDebugMode) {
      DevToolsService.instance.onGameAttached(this);
    }
  }

  @override
  @mustCallSuper
  void detach() {
    super.detach();
    if (kDebugMode) {
      DevToolsService.instance.onGameDetached();
    }
  }

  /// This implementation of render renders each component, making sure the
  /// canvas is reset for each one.
  ///
  /// You can override it further to add more custom behavior.
  /// Beware of that if you are rendering components without using this method;
  /// you must be careful to save and restore the canvas to avoid components
  /// interfering with each others rendering.
  @override
  @mustCallSuper
  void render(Canvas canvas) {
    if (parent == null) {
      renderTree(canvas);
    }
  }

  @override
  void renderTree(Canvas canvas) {
    if (parent != null) {
      render(canvas);
    }
    for (final component in children) {
      component.renderTree(canvas);
    }
  }

  @override
  @mustCallSuper
  void update(double dt) {
    if (parent == null) {
      // Lifecycle events are processed before the traversal so that they
      // complete even while the traversal is paused through a time scale.
      processLifecycleEvents();
      updateTree(dt);
    }
  }

  @override
  void updateSubtree(double dt) {
    if (parent != null) {
      processLifecycleEvents();
      update(dt);
    }
    updateChildrenFlat(dt);
  }

  /// This passes the new size along to every component in the tree via their
  /// [Component.onGameResize] method, enabling each one to make their decision
  /// of how to handle the resize event.
  ///
  /// It also updates the [size] field of the class to be used by later added
  /// components and other methods.
  /// You can override it further to add more custom behavior, but you should
  /// seriously consider calling the super implementation as well.
  @override
  @mustCallSuper
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    // This work-around is needed since the camera has the highest priority and
    // [size] uses [viewport.virtualSize], so the viewport needs to be updated
    // first since users will be using `game.size` in their [onGameResize]
    // methods.
    camera.viewport.onGameResize(size);
    // [onGameResize] is declared both in [Component] and in [Game]. Since
    // there is no way to explicitly call the [Component]'s implementation,
    // we propagate the event to [FlameGame]'s children manually.
    handleResize(size);
    for (final child in children) {
      child.onParentResize(size);
    }
  }

  /// Ensure that all pending tree operations finish.
  ///
  /// Awaiting on this future ensures that all pending operations of adding
  /// components into the tree are fully materialized, waiting for any
  /// components that are still loading.
  ///
  /// The `GameWidget` awaits this future when the game is first shown, so
  /// that the game only starts, and the loading widget is only removed, once
  /// the whole initial component tree has been loaded and mounted.
  ///
  /// A component that fails to load does not block this future; its error is
  /// reported through its [Component.loaded] future, or the current [Zone] if
  /// nothing is awaiting that future.
  ///
  /// Warning: since every pending component has to finish loading and
  /// mounting first, this future never completes if the tree can never
  /// settle. That happens when a component in the tree has an [onLoad] that
  /// never completes, for example one that awaits something which only
  /// happens once the game is running. Such a component keeps the
  /// `GameWidget` on the loading widget until it is removed from the tree.
  /// The same happens when a component is added to a parent that is not
  /// itself part of the game tree: it never starts loading, since loading
  /// only begins once its parent is mounted, so it blocks this future in
  /// the same way until either the parent is added to the game or the
  /// orphaned component is removed.
  @override
  Future<void> ready() async {
    while (isProcessingLifecycleEvents) {
      // This call came from inside a lifecycle callback, which runs while
      // [processLifecycleEvents] is iterating over the event queue. Since
      // the queue only supports one iteration at a time, wait until the
      // current processing pass has finished.
      await null;
    }
    var wake = Completer<void>();
    void wakeUp() {
      if (!wake.isCompleted) {
        wake.complete();
      }
    }

    final watchedChildren = <Component>{};
    while (hasLifecycleEvents) {
      processLifecycleEvents();
      if (!hasLifecycleEvents) {
        break;
      }
      if (wake.isCompleted) {
        wake = Completer<void>();
      }
      var hasLoadingChildren = false;
      // Safe to iterate plainly: this always runs after
      // [processLifecycleEvents] has returned, so it is never nested inside
      // its own iteration over the same queue.
      for (final event in queue) {
        final child = event.child;
        if (child == null || !child.isLoading) {
          continue;
        }
        hasLoadingChildren = true;
        if (watchedChildren.add(child)) {
          child.loadSettled.then((_) => wakeUp());
        }
      }
      if (hasLoadingChildren) {
        // Sleep until a load settles, or until the event queue is changed
        // from the outside, for example by a component being removed while
        // it is still loading.
        await Future.any([wake.future, nextLifecycleEventMutation]);
      } else {
        // The queue is stuck on a component added to a parent that is not
        // part of the game tree, so it will never start loading on its own.
        // Wait for the queue to change, for example because that parent, or
        // the stuck component itself, is added to or removed from the tree.
        await nextLifecycleEventMutation;
      }
    }
  }

  /// Whether a point is within the boundaries of the visible part of the game.
  @override
  bool containsLocalPoint(Vector2 point) {
    return point.x >= 0 &&
        point.y >= 0 &&
        point.x < canvasSize.x &&
        point.y < canvasSize.y;
  }

  /// Returns the current time in seconds with microseconds precision.
  ///
  /// This is compatible with the `dt` value used in the [update] method.
  double currentTime() {
    return DateTime.now().microsecondsSinceEpoch.toDouble() /
        Duration.microsecondsPerSecond;
  }

  /// Returns a [ComponentsNotifier] for the given type [W].
  ///
  /// This method handles duplications, so there will never be
  /// more than one [ComponentsNotifier] for a given type, meaning
  /// that this method can be called as many times as needed for a type.
  ComponentsNotifier<T> componentsNotifier<T extends Component>() {
    for (final notifier in notifiers) {
      if (notifier is ComponentsNotifier<T>) {
        return notifier;
      }
    }
    final notifier = ComponentsNotifier<T>(
      descendants().whereType<T>().toList(),
    );
    notifiers.add(notifier);
    return notifier;
  }

  @internal
  void propagateToApplicableNotifiers(
    Component component,
    void Function(ComponentsNotifier) callback,
  ) {
    for (final notifier in notifiers) {
      if (notifier.applicable(component)) {
        callback(notifier);
      }
    }
  }

  /// Whether the game should pause when the app is backgrounded.
  ///
  /// On the latest Flutter stable at the time of writing (3.13),
  /// this is only working on Android and iOS.
  ///
  /// Defaults to true.
  bool pauseWhenBackgrounded = true;
  bool _pausedBecauseBackgrounded = false;

  @visibleForTesting
  bool get isPausedOnBackground => _pausedBecauseBackgrounded;

  @override
  @mustCallSuper
  void lifecycleStateChange(AppLifecycleState state) {
    super.lifecycleStateChange(state);
    switch (state) {
      case AppLifecycleState.resumed:
      case AppLifecycleState.inactive:
        if (_pausedBecauseBackgrounded) {
          resumeEngine();
        }
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        if (pauseWhenBackgrounded && !isPaused) {
          pauseEngine();
          _pausedBecauseBackgrounded = true;
        }
    }
  }

  @override
  void pauseEngine() {
    _pausedBecauseBackgrounded = false;
    super.pauseEngine();
  }

  @override
  void resumeEngine() {
    _pausedBecauseBackgrounded = false;
    super.resumeEngine();
  }

  @override
  @mustCallSuper
  void onHotReload() {
    super.onHotReload();
    handleHotReload();
  }

  /// Removes all children from the game and clears all caches.
  ///
  /// This will call [onRemove] on all components in the tree, clear
  /// the [images] and [assets] caches, and process all pending
  /// lifecycle events.
  ///
  /// After calling this method, the game is in a clean state with no
  /// components or cached resources.
  void dispose() {
    removeAll(children);
    processLifecycleEvents();
    images.clearCache();
    assets.clearCache();
  }
}
