import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/extensions.dart';
import 'package:flame/src/camera/behaviors/viewport_aware_bounds_behavior.dart';
import 'package:flame/src/camera/viewport.dart';
import 'package:flame/src/camera/viewports/fixed_resolution_viewport.dart';
import 'package:flame/src/effects/provider_interfaces.dart';
import 'package:flame/src/game/notifying_vector2.dart';
import 'package:flame/src/game/transform2d.dart';
import 'package:meta/meta.dart';

/// [Viewfinder] is a part of a [CameraComponent] system that controls which
/// part of the game world is currently visible through a viewport.
///
/// The viewfinder contains the game point that is currently at the
/// "cross-hairs" of the viewport ([position]), the [zoom] level, and the
/// [angle] of rotation of the camera.
///
/// If you add children to the [Viewfinder] they will appear like HUDs i.e.
/// statically in front of the world.
class Viewfinder({
  super.key,
}) extends Component
    implements
        AnchorProvider,
        AngleProvider,
        PositionProvider,
        ScaleProvider,
        CoordinateTransform {
  /// Transform matrix used by the viewfinder.
  final Transform2D transform = Transform2D();

  final NotifyingVector2 _position = NotifyingVector2.zero();

  this {
    _position.addListener(_onPositionChanged);
  }

  /// The game coordinates of a point that is to be positioned at the center
  /// of the viewport.
  @override
  NotifyingVector2 get position => _position;
  @override
  set position(Vector2 value) => _position.setFrom(value);

  void _onPositionChanged() {
    transform.offset.setValues(-_position.x, -_position.y);
    visibleRect = null;
  }

  /// Zoom level of the game.
  ///
  /// The default zoom value of 1 means that the world coordinates are in 1:1
  /// correspondence with the pixels on the screen. Zoom levels higher than 1
  /// make the world appear closer: each unit of game coordinate systems maps
  /// to [zoom] pixels on the screen. Conversely, when [zoom] is less than 1,
  /// the game world will appear further away and smaller in size.
  ///
  /// When the camera has [CameraComponent.pixelSnapping] enabled, the world is
  /// rendered with the closest zoom level at which each unit of the game
  /// coordinate system covers a whole number of physical pixels. This property
  /// still returns the value that was set, so that the zoom can be changed
  /// gradually, while the scale of the [transform] is the snapped zoom level.
  ///
  /// See also: [visibleGameSize] for setting the zoom level dynamically.
  double get zoom => _zoom;
  double _zoom = 1;
  set zoom(double value) {
    assert(value > 0, 'zoom level must be positive: $value');
    _zoom = value;
    _zoomIsFitted = false;
    _applyZoom();
  }

  /// Whether the [zoom] was calculated from the [visibleGameSize], in which
  /// case it may only be snapped downwards, so that the whole of the
  /// [visibleGameSize] stays visible.
  bool _zoomIsFitted = false;

  final Vector2 _scale = Vector2.all(1);

  /// Applies the [zoom] to the [transform], after snapping it to whole
  /// physical pixels if the camera has [CameraComponent.pixelSnapping] enabled.
  void _applyZoom() {
    transform.scale = _scale..setAll(_snapZoom(_zoom));
    visibleRect = null;
  }

  double _snapZoom(double zoom) {
    final camera = parent;
    if (camera is! CameraComponent) {
      return zoom;
    }
    final pixelRatio = camera.snappingPixelRatio;
    if (pixelRatio == null) {
      return zoom;
    }
    // The number of physical pixels that a unit of the world covers at a zoom
    // level of 1.
    final pixelsPerUnit = pixelRatio * camera.viewportScale;
    final pixels = zoom * pixelsPerUnit;
    final snappedPixels = _zoomIsFitted
        ? (pixels + 1e-4).floorToDouble()
        : pixels.roundToDouble();
    // A unit of the world can't be snapped to less than one physical pixel.
    return snappedPixels >= 1 ? snappedPixels / pixelsPerUnit : zoom;
  }

  /// Rotation angle of the game world, in radians.
  ///
  /// The rotation is around the axis that is perpendicular to the screen.
  @override
  double get angle => -transform.angle;
  @override
  set angle(double value) {
    transform.angle = -value;
    visibleRect = null;
  }

  /// The point within the viewport that is considered the "logical center" of
  /// the camera.
  ///
  /// This anchor is relative to the viewport's bounding rect, and by default
  /// is at the center of the viewport.
  ///
  /// The "logical center" of the camera means the point within the viewport
  /// where the viewfinder's focus is located at. It is at this point within
  /// the viewport that the world's point [position] will be displayed.
  @override
  Anchor get anchor => _anchor;
  Anchor _anchor = Anchor.center;
  @override
  set anchor(Anchor value) {
    _anchor = value;
    onViewportResize();
  }

  /// The [considerViewport] flag is read-only and cannot be set except through
  /// [CameraComponent.setBounds] as an optional parameter.
  ///
  /// If this value is true, a child component [ViewportAwareBoundsBehavior]
  /// exists whose purpose is to keep the viewfinder's visible area in bounds
  /// of the viewport w.r.t. the bounds shape.
  ///
  /// If this value is false, then no child [ViewportAwareBoundsBehavior]
  /// will be present. False is the initial value.
  bool get considerViewport =>
      firstChild<ViewportAwareBoundsBehavior>() != null;

  /// Reference to the parent camera.
  CameraComponent get camera => parent! as CameraComponent;

  /// Convert a point from the global coordinate system to the viewfinder's
  /// coordinate system.
  ///
  /// Use [output] to send in a Vector2 object that will be used to avoid
  /// creating a new Vector2 object in this method.
  ///
  /// Opposite of [localToGlobal].
  Vector2 globalToLocal(Vector2 point, {Vector2? output}) {
    return transform.globalToLocal(point, output: output);
  }

  /// Convert a point from the viewfinder's coordinate system to the global
  /// coordinate system.
  ///
  /// Use [output] to send in a Vector2 object that will be used to avoid
  /// creating a new Vector2 object in this method.
  ///
  /// Opposite of [globalToLocal].
  Vector2 localToGlobal(Vector2 point, {Vector2? output}) {
    return transform.localToGlobal(point, output: output);
  }

  /// How much of a game world ought to be visible through the viewport.
  ///
  /// When this property is non-null, the viewfinder will automatically select
  /// the maximum zoom level such that a rectangle of size [visibleGameSize]
  /// (in game coordinates) is visible through the viewport. If you want a
  /// certain dimension to be unconstrained, set it to zero.
  ///
  /// For example, if `visibleGameSize` is set to `[100.0, 0.0]`, the zoom level
  /// will be chosen such that 100 game units will be visible across the width
  /// of the viewport. Likewise, setting `visibleGameSize` to `[5.0, 10.0]`
  /// will ensure that 5 or more game units are visible across the width of the
  /// viewport, and 10 or more game units across the height.
  ///
  /// This property is an alternative way to set the [zoom] level for the
  /// viewfinder. It is persistent too: if the size of the viewport changes,
  /// the zoom will be recalculated to fit the constraint.
  ///
  /// The zoom is calculated against the viewport's [Viewport.virtualSize], so
  /// when used together with a [FixedResolutionViewport], the given region is
  /// fitted within the viewport's resolution.
  Vector2? get visibleGameSize => _visibleGameSize;
  Vector2? _visibleGameSize;
  set visibleGameSize(Vector2? value) {
    if (value == null || (value.x == 0 && value.y == 0)) {
      _visibleGameSize = null;
    } else {
      assert(
        value.x >= 0 && value.y >= 0,
        'visibleGameSize cannot be negative: $value',
      );
      _visibleGameSize = value;
      _updateZoom();
    }
  }

  final Vector2 _zeroVector = Vector2.zero();
  final Vector2 _topLeft = Vector2.zero();
  final Vector2 _bottomRight = Vector2.zero();
  final Vector2 _topRight = Vector2.zero();
  final Vector2 _bottomLeft = Vector2.zero();

  /// See [CameraComponent.visibleWorldRect].
  @internal
  Rect get visibleWorldRect => visibleRect ??= computeVisibleRect();
  @internal
  Rect? visibleRect;
  @protected
  Rect computeVisibleRect() {
    final viewportSize = camera.viewport.virtualSize;
    final currentTransform = transform;
    currentTransform.globalToLocal(_zeroVector, output: _topLeft);
    currentTransform.globalToLocal(viewportSize, output: _bottomRight);
    var minX = min(_topLeft.x, _bottomRight.x);
    var minY = min(_topLeft.y, _bottomRight.y);
    var maxX = max(_topLeft.x, _bottomRight.x);
    var maxY = max(_topLeft.y, _bottomRight.y);
    if (angle != 0) {
      _topRight.setValues(viewportSize.x, 0);
      _bottomLeft.setValues(0, viewportSize.y);
      currentTransform.globalToLocal(_topRight, output: _topRight);
      currentTransform.globalToLocal(_bottomLeft, output: _bottomLeft);
      minX = min(minX, min(_topRight.x, _bottomLeft.x));
      minY = min(minY, min(_topRight.y, _bottomLeft.y));
      maxX = max(maxX, max(_topRight.x, _bottomLeft.x));
      maxY = max(maxY, max(_topRight.y, _bottomLeft.y));
    }
    return Rect.fromLTRB(minX, minY, maxX, maxY);
  }

  /// Set [zoom] level based on the [_visibleGameSize].
  void _updateZoom() {
    final visibleGameSize = _visibleGameSize;
    if (visibleGameSize != null) {
      final viewportSize = camera.viewport.virtualSize;
      final zoomX = viewportSize.x / visibleGameSize.x;
      final zoomY = viewportSize.y / visibleGameSize.y;
      final newZoom = min(zoomX, zoomY);
      // The viewport can have an empty size before it has been laid out.
      if (newZoom > 0 && newZoom.isFinite) {
        // The setter is used since subclasses can override it to scale the
        // zoom, and it has to be marked as fitted after it, since the setter
        // is otherwise for zoom levels that are set explicitly.
        zoom = newZoom;
        _zoomIsFitted = true;
      }
    }
    _applyZoom();
  }

  @override
  Vector2 parentToLocal(Vector2 point) {
    return globalToLocal(point);
  }

  @override
  Vector2 localToParent(Vector2 point) {
    return localToGlobal(point);
  }

  /// Called by the viewport when its size changes.
  @internal
  void onViewportResize() {
    if (parent != null) {
      // The zoom has to be updated first, so that the camera's bounds aren't
      // updated for the new size of the viewport with the old zoom.
      _updateZoom();
      final viewportSize = camera.viewport.virtualSize;
      transform.position.x = viewportSize.x * _anchor.x;
      transform.position.y = viewportSize.y * _anchor.y;
      visibleRect = null;
    }
  }

  @mustCallSuper
  @override
  void onLoad() {
    // This has to be done here and on onMount so that it is available for
    // the CameraComponent.visibleWorldRect calculation in onLoad of the game.
    updateTransform();
  }

  @mustCallSuper
  @override
  void onMount() {
    assert(
      parent! is CameraComponent,
      'Viewfinder can only be mounted to a CameraComponent',
    );
    super.onMount();
    updateTransform();
  }

  @internal
  void updateTransform() => onViewportResize();

  /// [ScaleProvider]'s API.
  ///
  /// Both the getter and the setter go through [zoom], so that they stay in the
  /// same units when a subclass overrides it.
  @internal
  @override
  Vector2 get scale => _zoomVector..setAll(zoom);
  final Vector2 _zoomVector = Vector2.all(1);
  @internal
  @override
  set scale(Vector2 value) {
    assert(
      value.x == value.y,
      'Non-uniform scale cannot be applied to a Viewfinder: $value',
    );
    zoom = value.x;
  }
}
