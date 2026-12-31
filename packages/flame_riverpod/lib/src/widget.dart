import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_riverpod/flame_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
// ignore: implementation_imports
import 'package:riverpod/src/framework.dart';

/// A [GameWidget] that provides access to [Component]s using
/// [RiverpodComponentMixin] attached to [FlameGame]s using [RiverpodGameMixin]
/// access to Riverpod [Provider]s.
///
/// The corresponding [State] object ([RiverpodAwareGameWidgetState]) assumes
/// responsibilities associated with ConsumerStatefulElement in
/// `flutter_riverpod`.
class RiverpodAwareGameWidget<T extends Game>({
  required super.game,
  @override required final GlobalKey<RiverpodAwareGameWidgetState<T>> key,
  super.textDirection,
  super.loadingBuilder,
  super.errorBuilder,
  super.backgroundBuilder,
  super.overlayBuilderMap,
  super.initialActiveOverlays,
  super.focusNode,
  super.autofocus,
  super.mouseCursor,
  super.addRepaintBoundary,
}) extends GameWidget<T> {
  this : super(key: key);

  @override
  GameWidgetState<T> createState() => RiverpodAwareGameWidgetState<T>();
}

class RiverpodAwareGameWidgetState<T extends Game>()
    extends GameWidgetState<T> {
  RiverpodGameMixin get game => widget.game! as RiverpodGameMixin;

  bool _isForceBuilding = false;
  bool _hasQueuedBuild = false;

  late ProviderContainer _container = ProviderScope.containerOf(context);
  var _dependencies =
      <ProviderListenable<Object?>, ProviderSubscription<Object?>>{};
  Map<ProviderListenable<Object?>, ProviderSubscription<Object?>>?
  _oldDependencies;
  final _listeners = <ProviderSubscription<Object?>>[];
  List<ProviderSubscription<Object?>>? _manualListeners;

  /// Rebuilds the [RiverpodAwareGameWidget] by calling [setState].
  /// As it is undesirable to call [setState] while the widget may be building,
  /// this function honours (potential) subsequent requests to rebuild by
  /// setting a flag.
  void forceBuild() {
    if (_isForceBuilding) {
      _hasQueuedBuild = true;
      return;
    }
    _isForceBuilding = true;
    // A one-shot callback: persistent ones can't be unregistered, so they
    // would keep this state (and the game) alive forever.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _isForceBuilding = false;

      if (_hasQueuedBuild && mounted) {
        _hasQueuedBuild = false;
        forceBuild();
      }
    });
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    game.widgetKey = (widget as RiverpodAwareGameWidget<T>).key;
  }

  @override
  void didUpdateWidget(covariant GameWidget<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    game.widgetKey = (widget as RiverpodAwareGameWidget<T>).key;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final newContainer = ProviderScope.containerOf(context);
    if (_container != newContainer) {
      _container = newContainer;
      for (final dependency in _dependencies.values) {
        dependency.close();
      }
      _dependencies.clear();
    }
  }

  @override
  void dispose() {
    // Below comments are from the implementation of ConsumerStatefulWidget:

    // Calling `super.unmount()` will call `dispose` on the state
    // And [ListenManual] subscriptions should be closed after `dispose`
    super.dispose();

    for (final dependency in _dependencies.values) {
      dependency.close();
    }
    for (var i = 0; i < _listeners.length; i++) {
      _listeners[i].close();
    }
    final manualListeners = _manualListeners?.toList();
    if (manualListeners != null) {
      for (final listener in manualListeners) {
        listener.close();
      }
      _manualListeners = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    try {
      _oldDependencies = _dependencies;
      for (var i = 0; i < _listeners.length; i++) {
        _listeners[i].close();
      }
      _listeners.clear();
      _dependencies = {};
      game.onBuild();
      return super.build(context);
    } finally {
      for (final dep in _oldDependencies!.values) {
        dep.close();
      }
      _oldDependencies = null;
    }
  }

  void _assertNotDisposed() {
    if (!context.mounted) {
      throw StateError('Cannot use "ref" after the widget was disposed.');
    }
  }

  Res watch<Res>(ProviderListenable<Res> target) {
    _assertNotDisposed();
    return _dependencies.putIfAbsent(target, () {
          final oldDependency = _oldDependencies?.remove(target);

          if (oldDependency != null) {
            return oldDependency;
          }

          return _container.listen<Res>(
            target,
            // setState call has been replaced with forceBuild,
            // to prevent setState calls while the widget is
            // building, which throws a framework error.
            (_, _) => forceBuild(),
          );
        }).read()
        as Res;
  }

  void listen<U>(
    ProviderListenable<U> provider,
    void Function(U? previous, U value) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
  }) {
    _assertNotDisposed();
    assert(
      context.debugDoingBuild,
      'ref.listen can only be used within the build method of a ConsumerWidget',
    );

    // We can't implement a fireImmediately flag because we wouldn't know
    // which listen call was preserved between widget rebuild, and we wouldn't
    // want to call the listener on every rebuild.
    final sub = _container.listen<U>(provider, listener, onError: onError);
    _listeners.add(sub);
  }

  bool exists(ProviderBase<Object?> provider) {
    _assertNotDisposed();
    return ProviderScope.containerOf(
      context,
      listen: false,
    ).read(provider.exists);
  }

  Res read<Res>(ProviderListenable<Res> provider) {
    _assertNotDisposed();
    return ProviderScope.containerOf(context, listen: false).read(provider);
  }

  S refresh<S>(Refreshable<S> provider) {
    _assertNotDisposed();
    return ProviderScope.containerOf(context, listen: false).refresh(provider);
  }

  void invalidate(ProviderOrFamily provider) {
    _assertNotDisposed();
    _container.invalidate(provider);
  }

  ProviderSubscription<Res> listenManual<Res>(
    ProviderListenable<Res> provider,
    void Function(Res? previous, Res next) listener, {
    void Function(Object error, StackTrace stackTrace)? onError,
    bool fireImmediately = false,
  }) {
    _assertNotDisposed();
    final listeners = _manualListeners ??= [];

    // Reading the container using "listen:false" to guarantee that this can
    // be used inside initState.
    final container = ProviderScope.containerOf(context, listen: false);

    final sub = container.listen<Res>(
      provider,
      listener,
      onError: onError,
      fireImmediately: fireImmediately,
      // ignore: from riverpod
    );

    // Hook-up on onClose to avoid memory leaks.
    final previousOnClose = sub.impl.onClose;
    sub.impl.onClose = () {
      previousOnClose?.call();
      // If the subscription is closed, we remove it from the manual listeners
      // so that it doesn't leak.
      _manualListeners?.remove(sub);
    };

    listeners.add(sub);

    return sub;
  }
}
