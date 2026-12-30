import 'dart:async';

import 'package:flame/cache.dart';
import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flame/src/flame.dart';
import 'package:flame/src/game/game_render_box.dart';
import 'package:flame/src/game/game_widget/gesture_detector_builder.dart';
import 'package:flame/src/game/overlay_manager.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:meta/meta.dart';

/// This gives access to a low-level game API, to not build everything from a
/// low level `FlameGame` should be used.
///
/// You can either extend this class, or add it as a mixin.
///
/// Methods [update] and [render] need to be implemented in order to connect
/// your class with the internal game loop.
abstract mixin class Game() {
  /// The cache of all images loaded into the game. This defaults to the global
  /// [Flame.images] cache, but you can replace it with a new cache instance if
  /// needed.
  Images images = Flame.images;

  /// The cache of all (non-image) assets loaded into the game. This defaults to
  /// the global [Flame.assets] cache, but you can replace this with another
  /// instance if needed.
  AssetsCache assets = Flame.assets;

  /// Used internally by various mixins that need to use gesture detection
  /// functionality in Flutter.
  late final GestureDetectorBuilder gestureDetectors = GestureDetectorBuilder(
    refreshWidget,
  );

  /// Set by the MouseMoveDispatcher to receive mouse events from the
  /// game widget.
  void Function(PointerHoverEvent event)? get mouseDetector => _mouseDetector;
  void Function(PointerHoverEvent event)? _mouseDetector;
  set mouseDetector(void Function(PointerHoverEvent event)? newMouseDetector) {
    _mouseDetector = newMouseDetector;
    refreshWidget();
  }

  /// Set by the MouseMoveDispatcher to receive mouse press events from the
  /// game widget so it can fire `onHoverCancel` on hovered `HoverCallbacks`
  /// components when the user presses a button while hovering.
  void Function(PointerDownEvent event)? get mousePressDetector =>
      _mousePressDetector;
  void Function(PointerDownEvent event)? _mousePressDetector;
  set mousePressDetector(
    void Function(PointerDownEvent event)? newMousePressDetector,
  ) {
    _mousePressDetector = newMousePressDetector;
    refreshWidget();
  }

  /// Set by the ScrollDispatcher to receive pointer scroll events from the
  /// game widget.
  void Function(PointerScrollEvent event)? get scrollDetector =>
      _scrollDetector;
  void Function(PointerScrollEvent event)? _scrollDetector;
  set scrollDetector(
    void Function(PointerScrollEvent event)? newScrollDetector,
  ) {
    _scrollDetector = newScrollDetector;
    refreshWidget();
  }

  /// Set by the KeyboardDispatcher to receive key events from the game widget.
  ///
  /// Unlike the other detectors, setting it doesn't refresh the widget: the
  /// game widget always listens to key events while it has focus.
  void Function(KeyEvent event)? keyDetector;

  /// This should update the state of the game.
  void update(double dt);

  /// This should render the game.
  void render(Canvas canvas);

  /// Just a reference back to the render box that is kept up to date by the
  /// engine.
  GameRenderBox get renderBox => _gameRenderBox!;
  GameRenderBox? _gameRenderBox;

  /// Build context set by [GameWidgetState] before the game is fully
  /// attached to the render tree. This allows components to access the
  /// build context during [onLoad] and [onMount].
  @internal
  BuildContext? widgetBuildContext;

  /// Currently attached build context. Can be null if not attached.
  BuildContext? get buildContext =>
      _gameRenderBox?.buildContext ?? widgetBuildContext;

  /// Whether the game widget was attached to the Flutter tree.
  bool get isAttached => _gameRenderBox != null;

  /// Current size of the game as provided by the framework; it will be null if
  /// layout has not been computed yet.
  ///
  /// Use [size] and [hasLayout] for safe access.
  Vector2? _size;

  /// This variable ensures that Game's [onLoad] is called no more than once.
  late final FutureOr<void> _onLoadFuture = onLoad();

  bool _debugOnLoadStarted = false;

  @internal
  FutureOr<void> load() async {
    assert(
      () {
        _debugOnLoadStarted = true;
        return true;
      }(),
    );
    return await _onLoadFuture;
  }

  /// To be used for tests that needs to evaluate the game after it has been
  /// loaded by the game widget.
  @visibleForTesting
  FutureOr<void> toBeLoaded() {
    assert(
      _debugOnLoadStarted,
      'Make sure the game has passed to a mounted '
      'GameWidget before calling toBeLoaded',
    );
    return _onLoadFuture;
  }

  @mustCallSuper
  @internal
  void mount() {
    onMount();
  }

  /// A future that completes when the game is fully ready to start.
  ///
  /// The `GameWidget` awaits this future after the game has been loaded and
  /// mounted, before the game is shown and the first update tick runs. By
  /// default it completes immediately; [FlameGame] overrides this to wait
  /// until the whole initial component tree has been loaded and mounted.
  ///
  /// Since this future is awaited on the startup critical path, an override
  /// that never completes keeps the game on the loading widget forever.
  Future<void> ready() async {}

  /// Incremented on every [start] and every removal, so that a [start] that
  /// was overtaken by either one stops instead of mounting a removed game.
  int _startGeneration = 0;

  /// Loads and mounts the game, waits until it is [ready] and runs the first
  /// update tick.
  ///
  /// This is the same startup sequence that the `GameWidget` runs, so it can
  /// be used to run a game without a widget, for example to render it to an
  /// image. The game needs a size before it starts, so call [onGameResize]
  /// first.
  ///
  /// If the game is removed before startup finishes, the remaining steps are
  /// skipped.
  @mustCallSuper
  Future<void> start() async {
    assertHasLayout();
    final generation = ++_startGeneration;
    await load();
    if (generation != _startGeneration) {
      return;
    }
    mount();
    await ready();
    if (generation != _startGeneration) {
      return;
    }
    if (!isPaused) {
      update(0);
    }
  }

  @mustCallSuper
  @internal
  void finalizeRemoval() {
    _startGeneration++;
    onRemove();
  }

  /// Current game viewport size, updated every resize via the [onGameResize]
  /// method hook.
  Vector2 get size {
    assertHasLayout();
    return _size!;
  }

  Vector2 get canvasSize {
    assertHasLayout();
    return _size!;
  }

  /// Indicates if this game instance is connected to a GameWidget that is live
  /// in the flutter widget tree.
  /// Once this is true, the game is ready to have its size used or in the case
  /// of a FlameGame, to receive components.
  bool get hasLayout => _size != null;

  /// Whether the game should consume pointer events at the given [position],
  /// rather than letting them through to the Flutter widgets behind it.
  ///
  /// Only consulted when the [GameWidget] is built with
  /// `HitTestBehavior.deferToChild`; the other behaviors decide without asking
  /// the game.
  ///
  /// The default returns `true`, so the game is opaque across its whole
  /// surface. To be transparent wherever no component handles input, add the
  /// `DeferHitTestToComponents` mixin, or override this with your own rule.
  bool containsEventHandlerAt(Vector2 position) => true;

  /// Returns the game background color.
  /// By default it will return a black color.
  /// It cannot be changed at runtime, because the game widget does not get
  /// rebuild when this value changes.
  Color backgroundColor() => const Color(0xFF000000);

  /// This is the resize hook; every time the game widget is resized, this hook
  /// is called.
  ///
  /// The default implementation just sets the new size on the size field
  @mustCallSuper
  void onGameResize(Vector2 size) {
    _size = (_size ?? Vector2.zero())..setFrom(size);
  }

  @protected
  void assertHasLayout() {
    assert(
      hasLayout,
      '"size" is not ready yet. Did you try to access it on the Game '
      'constructor? Use the "onLoad" method instead.',
    );
  }

  /// This is the lifecycle state change hook; every time the game is resumed,
  /// paused or suspended, this is called.
  ///
  /// The default implementation does nothing; override to use the hook.
  /// Check [AppLifecycleState] for details about the events received.
  void lifecycleStateChange(AppLifecycleState state) {}

  /// Method to perform late initialization of the [Game] class.
  ///
  /// Usually, this method is the main place where you initialize your [Game]
  /// class. This has several advantages over the traditional constructor:
  ///   - this method can be `async`;
  ///   - it is invoked when the size of the game widget is already known.
  ///
  /// The default implementation returns `null`, indicating that there is no
  /// need to await anything. When overriding this method, you have a choice
  /// whether to create a regular or async function.
  ///
  /// If you need an async [onLoad], then make your override return non-nullable
  /// `Future<void>`:
  /// ```dart
  /// @override
  /// Future<void> onLoad() async {
  ///   // your code here
  /// }
  /// ```
  ///
  /// Alternatively, if your [onLoad] function doesn't use any `await`ing, then
  /// you can declare it as a regular method and then return `null`:
  /// ```dart
  /// @override
  /// Future<void>? onLoad() {
  ///   // your code here
  ///   return null;
  /// }
  /// ```
  ///
  /// The engine ensures that this method will be called exactly once during
  /// the lifetime of the [Game] instance. Do not call this method manually.
  FutureOr<void> onLoad() => null;

  void onMount() {}

  /// Marks game as attached to any Flutter widget tree.
  ///
  /// Should not be called manually.
  void attach(PipelineOwner owner, GameRenderBox gameRenderBox) {
    if (isAttached) {
      throw UnsupportedError(
        '''
      Game attachment error:
      A game instance can only be attached to one widget at a time.
      ''',
      );
    }
    _gameRenderBox = gameRenderBox;
    if (!_isInternalRefresh) {
      onAttach();
    }
    _isInternalRefresh = false;
  }

  /// Called when the game has been attached. This can be overridden
  /// to add logic that requires the game to already be attached
  /// to the widget tree.
  void onAttach() {}

  /// Marks game as no longer attached to any Flutter widget tree.
  ///
  /// Should not be called manually.
  void detach() {
    if (!_isInternalRefresh) {
      onDetach();
    }
    _gameRenderBox = null;
  }

  /// Called when the game is about to be removed from the Flutter widget tree,
  /// but before it is actually removed. See the docs for an example on how to
  /// do cleanups to avoid memory leaks.
  void onRemove() {}

  /// Called when Flutter's hot reload is triggered.
  ///
  /// [FlameGame] overrides this to propagate the notification
  /// to all components in the component tree.
  void onHotReload() {}

  /// Called when the GameWidget is disposed by Flutter.
  void onDispose() {}

  /// Called after the game has left the widget tree.
  /// This can be overridden to add logic that requires the game
  /// not be on the flutter widget tree anymore.
  void onDetach() {}

  /// Converts a global coordinate (i.e. w.r.t. the app itself) to a local
  /// coordinate (i.e. w.r.t. he game widget).
  /// If the widget occupies the whole app ("full screen" games), or is not
  /// attached to Flutter, this operation is the identity.
  Vector2 convertGlobalToLocalCoordinate(Vector2 point) {
    if (!isAttached) {
      return point.clone();
    }
    return _gameRenderBox!.globalToLocal(point.toOffset()).toVector2();
  }

  /// Converts a local coordinate (i.e. w.r.t. the game widget) to a global
  /// coordinate (i.e. w.r.t. the app itself).
  /// If the widget occupies the whole app ("full screen" games), or is not
  /// attached to Flutter, this operation is the identity.
  Vector2 convertLocalToGlobalCoordinate(Vector2 point) {
    if (!isAttached) {
      return point.clone();
    }
    return _gameRenderBox!.localToGlobal(point.toOffset()).toVector2();
  }

  /// Utility method to load and cache the image for a sprite based on its
  /// options.
  ///
  /// The [path] is the full path of the asset, as declared in the
  /// `pubspec.yaml`, for example `assets/images/player.png`.
  Future<Sprite> loadSprite(
    String path, {
    Vector2? srcSize,
    Vector2? srcPosition,
  }) {
    return Sprite.load(
      path,
      srcPosition: srcPosition,
      srcSize: srcSize,
      images: images,
    );
  }

  /// Utility method to load and cache the image for a sprite animation based on
  /// its options.
  ///
  /// The [path] is the full path of the asset, as declared in the
  /// `pubspec.yaml`, for example `assets/images/player.png`.
  Future<SpriteAnimation> loadSpriteAnimation(
    String path,
    SpriteAnimationData data,
  ) {
    return SpriteAnimation.load(
      path,
      data,
      images: images,
    );
  }

  bool _isPaused = false;

  /// Whether the engine is currently paused or running.
  bool get isPaused => _isPaused;

  /// Pauses or resumes the engine.
  set isPaused(bool value) {
    _isPaused = value;

    final gameLoop = _gameRenderBox?.gameLoop;
    if (gameLoop != null) {
      if (value) {
        gameLoop.stop();
      } else {
        gameLoop.start();
      }
    }
  }

  /// Pauses the engine game loop execution.
  void pauseEngine() {
    _isPaused = true;
    _gameRenderBox?.gameLoop?.stop();
  }

  /// Resumes the engine game loop execution.
  void resumeEngine() {
    _isPaused = false;
    _gameRenderBox?.gameLoop?.start();
  }

  double _gameLoopTimeScale = 1;

  /// How fast the time passes in the running game loop, where 1 is the normal
  /// speed.
  ///
  /// This is for the development tools, a game changes its own speed with
  /// `HasTimeScale`. The two are independent and are multiplied. The time that
  /// is passed to [stepEngine] is not scaled by this.
  @internal
  double get gameLoopTimeScale => _gameLoopTimeScale;

  @internal
  set gameLoopTimeScale(double value) {
    _gameLoopTimeScale = value;
    _gameRenderBox?.gameLoop?.timeScale = value;
  }

  /// Steps the engine game loop by one frame. Works only if the engine is in
  /// paused state. By default step time is assumed to be 1/60th of a second.
  void stepEngine({double stepTime = 1 / 60}) {
    if (_isPaused) {
      _isPaused = false;
      _gameRenderBox?.gameLoop?.step(stepTime);
      _isPaused = true;
    }
  }

  /// A property that stores an [OverlayManager]
  ///
  /// This is useful to render widgets on top of a game, such as a pause menu.
  /// Overlays can be made visible via [overlays].add or hidden via
  /// [overlays].remove.
  ///
  /// For example:
  /// ```dart
  /// final pauseOverlayIdentifier = 'PauseMenu';
  /// overlays.add(pauseOverlayIdentifier); // marks 'PauseMenu' to be rendered.
  /// overlays.remove(pauseOverlayIdentifier); // hides 'PauseMenu'.
  /// ```
  late final overlays = OverlayManager(this);

  final List<WidgetComponent> _widgetComponents = [];

  /// The [WidgetComponent]s that are currently mounted in this game, in the
  /// order they were mounted. The `GameWidget` builds the widget of each of
  /// them as a child of the game's render box.
  @internal
  List<WidgetComponent> get widgetComponents => _widgetComponents;

  /// Registers a mounted [WidgetComponent] so that its widget is built into
  /// the widget tree. Called by the component itself when it is mounted.
  @internal
  void registerWidgetComponent(WidgetComponent component) {
    if (_widgetComponents.contains(component)) {
      return;
    }
    _widgetComponents.add(component);
    refreshWidget(isInternalRefresh: false);
  }

  /// Removes a [WidgetComponent] that is no longer mounted. Called by the
  /// component itself when it is removed.
  @internal
  void unregisterWidgetComponent(WidgetComponent component) {
    if (_widgetComponents.remove(component)) {
      refreshWidget(isInternalRefresh: false);
    }
  }

  /// Used to change the mouse cursor of the GameWidget running this game.
  /// Setting the value to null will make the GameWidget defer the choice
  /// of the cursor to the closest region available on the tree.
  MouseCursor get mouseCursor => _mouseCursor;
  MouseCursor _mouseCursor = MouseCursor.defer;

  set mouseCursor(MouseCursor value) {
    _mouseCursor = value;
    refreshWidget();
  }

  @visibleForTesting
  final List<VoidCallback> gameStateListeners = [];

  void addGameStateListener(VoidCallback callback) {
    gameStateListeners.add(callback);
  }

  void removeGameStateListener(VoidCallback callback) {
    gameStateListeners.remove(callback);
  }

  bool _isInternalRefresh = false;

  /// When a Game is attached to a `GameWidget`, this method will force that
  /// widget to be rebuilt. This can be used when updating any property which is
  /// implemented within the Flutter tree.
  ///
  /// When [isInternalRefresh] is passed as false it will trigger the `onAttach`
  /// and `onDetach` events; otherwise, those events will not be called.
  ///
  /// An internal refresh only silences the detach and re-attach of a game that
  /// is already attached. Before the first attach it changes nothing, so that
  /// attach still calls `onAttach`.
  @internal
  void refreshWidget({bool isInternalRefresh = true}) {
    _isInternalRefresh = isInternalRefresh && isAttached;
    gameStateListeners.forEach((callback) => callback());
  }
}
