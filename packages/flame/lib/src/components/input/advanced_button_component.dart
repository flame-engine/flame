import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/layout.dart';
import 'package:flutter/foundation.dart';

/// The [AdvancedButtonComponent] has different skins for
/// different button states.
/// The [defaultSkin] must be added to the constructor or
/// if you are inheriting - defined in the onLod method.
///
/// The label is a [PositionComponent] and is added
/// to the foreground of the button. The label is automatically aligned to
/// the center of the button.
///
/// Note: You have to set the skins that you want to use ([defaultSkin],
/// [downSkin], [hoverSkin], [disabledSkin], [defaultLabel]) in [onLoad]
/// if you are not passing them in through the constructor.
class AdvancedButtonComponent({
  /// Callback for what should happen when the button is pressed.
  var void Function()? onPressed,

  /// Callback for what should happen when the button is released.
  var void Function()? onReleased,

  /// Callback for what should happen when the tap is cancelled, for example
  /// when the pointer is dragged outside of the button before it is released.
  var void Function()? onCancelled,

  /// Callback when button state changes
  var void Function(ButtonState state)? onChangeState,
  PositionComponent? defaultSkin,
  PositionComponent? downSkin,
  PositionComponent? hoverSkin,
  PositionComponent? disabledSkin,
  PositionComponent? defaultLabel,
  PositionComponent? disabledLabel,
  super.size,
  super.position,
  super.scale,
  super.angle,
  super.anchor,
  super.children,
  super.priority,
}) extends PositionComponent with HoverCallbacks, TapCallbacks {
  this {
    this.defaultSkin = defaultSkin;
    this.downSkin = downSkin;
    this.hoverSkin = hoverSkin;
    this.disabledSkin = disabledSkin;
    this.defaultLabel = defaultLabel;
    this.disabledLabel = disabledLabel;
    size.addListener(_updateSizes);
  }

  @mustCallSuper
  @override
  Future<void> onLoad() async {
    super.onLoad();
    add(skinContainer);
    add(labelAlignContainer);
  }

  @protected
  final skinContainer = Component();

  @protected
  AlignComponent labelAlignContainer = AlignComponent(alignment: Anchor.center);

  @override
  @mustCallSuper
  void onMount() {
    super.onMount();
    assert(
      defaultSkin != null,
      'The defaultSkin has to either be passed '
      'in as an argument or set in onLoad',
    );
    if (_state.isDefault && !contains(defaultSkin!)) {
      defaultSkin!.parent = skinContainer;
    }
  }

  @protected
  bool isPressed = false;

  @override
  @mustCallSuper
  void onTapDown(TapDownEvent event) {
    if (_isDisabled) {
      return;
    }
    onPressed?.call();
    isPressed = true;
    updateState();
  }

  @override
  void onTapUp(TapUpEvent event) {
    // The press has ended even if the button was disabled during it.
    isPressed = false;
    if (_isDisabled) {
      return;
    }
    updateState();
    onReleased?.call();
  }

  @override
  void onTapCancel(TapCancelEvent event) {
    isPressed = false;
    if (_isDisabled) {
      return;
    }
    updateState();
    onCancelled?.call();
  }

  @override
  void onHoverEnter() {
    updateState();
  }

  @override
  void onHoverExit() {
    isPressed = false;
    updateState();
  }

  Map<ButtonState, PositionComponent?> skinsMap = {};

  PositionComponent? get defaultSkin => skinsMap[ButtonState.up];

  set defaultSkin(PositionComponent? value) {
    skinsMap[ButtonState.up] = value;
    if (size.isZero()) {
      size = skinsMap[ButtonState.up]?.size ?? Vector2.zero();
    }
    invalidateSkins();
  }

  set downSkin(PositionComponent? value) {
    skinsMap[ButtonState.down] = value;
    invalidateSkins();
  }

  set hoverSkin(PositionComponent? value) {
    skinsMap[ButtonState.hover] = value;
    invalidateSkins();
  }

  set disabledSkin(PositionComponent? value) {
    skinsMap[ButtonState.disabled] = value;
    invalidateSkins();
  }

  Map<ButtonState, PositionComponent?> labelsMap = {};

  PositionComponent? get defaultLabel => labelsMap[ButtonState.up];

  set defaultLabel(PositionComponent? value) {
    labelsMap[ButtonState.up] = value;
    updateLabel();
  }

  set disabledLabel(PositionComponent? value) {
    labelsMap[ButtonState.disabled] = value;
    updateLabel();
  }

  @protected
  void invalidateSkins() {
    _updateSizes();
    _updateSkin();
  }

  bool _isDisabled = false;

  /// Whether the button is disabled.
  ///
  /// A disabled button doesn't react to taps, and none of its tap callbacks
  /// are called.
  bool get isDisabled => _isDisabled;

  set isDisabled(bool value) {
    if (_isDisabled == value) {
      return;
    }
    _isDisabled = value;
    updateState();
  }

  void _updateSizes() {
    for (final skin in skinsMap.values) {
      skin?.size = size;
    }
  }

  @protected
  void updateState() {
    if (isDisabled) {
      setState(ButtonState.disabled);
      return;
    }
    if (isPressed) {
      setState(ButtonState.down);
      return;
    }
    if (isHovered) {
      setState(ButtonState.hover);
      return;
    }
    setState(ButtonState.up);
  }

  ButtonState _state = ButtonState.up;

  @protected
  void setState(ButtonState value) {
    if (_state == value) {
      return;
    }
    _state = value;
    _updateSkin();
    updateLabel();
    onChangeState?.call(_state);
  }

  void _updateSkin() {
    _removeSkins();
    setSkin(_state);
  }

  @protected
  void setSkin(ButtonState state) {
    (skinsMap[state] ?? defaultSkin)?.parent = skinContainer;
  }

  void _removeSkins() {
    for (final skins in skinsMap.values) {
      skins?.parent = null;
    }
  }

  @protected
  void updateLabel() {
    _removeLabels();
    addLabel(_state);
  }

  @protected
  void addLabel(ButtonState state) {
    labelAlignContainer.child = labelsMap[state] ?? defaultLabel;
  }

  void _removeLabels() {
    for (final label in labelsMap.values) {
      label?.parent = null;
    }
  }

  @protected
  bool hasSkinForState(ButtonState state) {
    return skinsMap[state] != null;
  }
}

enum ButtonState() {
  up,
  upAndSelected,
  down,
  downAndSelected,
  hover,
  hoverAndSelected,
  disabled,
  disabledAndSelected;

  bool get isDefault {
    return this == ButtonState.up;
  }

  bool get isDefaultSelected {
    return this == ButtonState.upAndSelected;
  }

  bool get isNotDefault {
    return !isDefault;
  }

  bool get isDown {
    return this == ButtonState.down;
  }

  bool get isDownAndSelected {
    return this == ButtonState.downAndSelected;
  }

  bool get isHover {
    return this == ButtonState.hover;
  }

  bool get isHoverAndSelected {
    return this == ButtonState.hoverAndSelected;
  }

  bool get isDisabled {
    return this == ButtonState.disabled;
  }

  bool get isDisabledAndSelected {
    return this == ButtonState.disabledAndSelected;
  }
}
