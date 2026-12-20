# Keyboard Input

This includes documentation for keyboard inputs.


## Intro

The keyboard API on flame relies on the
[Flutter's Focus widget](https://api.flutter.dev/flutter/widgets/Focus-class.html).

To customize focus behavior, see [Controlling focus](#controlling-focus).

There are two ways a game can react to key strokes; at the game level and at a component level.
For each we have a mixin that can me added to a `Game` or `Component` class.


### Receive keyboard events in a game level

To make a `Game` sub class sensitive to key stroke, mix it with `KeyboardEvents`.

After that, it will be possible to override an `onKeyEvent` method.

This method receives two parameters, first the
[`KeyEvent`](https://api.flutter.dev/flutter/services/KeyEvent-class.html)
that triggers the callback in the first place. The second is a set of the currently pressed
[`LogicalKeyboardKey`](https://api.flutter.dev/flutter/services/LogicalKeyboardKey-class.html).

The return value is a
[`KeyEventResult`](https://api.flutter.dev/flutter/widgets/KeyEventResult.html).

`KeyEventResult.handled` will tell the framework that the key stroke was resolved inside of Flame
and skip any other keyboard handler widgets apart of `GameWidget`.

`KeyEventResult.ignored` will tell the framework to keep testing this event in any other keyboard
handler widget apart of `GameWidget`. If the event is not resolved by any handler, the framework
will trigger `SystemSoundType.alert`.

`KeyEventResult.skipRemainingHandlers` is very similar to `.ignored`, apart from the fact that will
skip any other handler widget and will straight up play the alert sound.

Minimal example:

```dart
class MyGame extends FlameGame with KeyboardEvents {
  // ...
  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    final isKeyDown = event is KeyDownEvent;

    final isSpace = keysPressed.contains(LogicalKeyboardKey.space);

    if (isSpace && isKeyDown) {
      if (keysPressed.contains(LogicalKeyboardKey.altLeft) ||
          keysPressed.contains(LogicalKeyboardKey.altRight)) {
        this.shootHarder();
      } else {
        this.shoot();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}
```


### Receive keyboard events in a component level

To receive keyboard events directly in components, there is the mixin `KeyboardHandler`.

Similarly to `TapCallbacks` and `DragCallbacks`, `KeyboardHandler` can be mixed into any subclass of
`Component`.

KeyboardHandlers must only be added to games that are mixed with `HasKeyboardHandlerComponents`.

> ⚠️ Note: If `HasKeyboardHandlerComponents` is used, you must remove `KeyboardEvents`
> from the game mixin list to avoid conflicts.

After applying `KeyboardHandler`, it will be possible to override an `onKeyEvent` method.

This method receives two parameters. First the
[`KeyEvent`](https://api.flutter.dev/flutter/services/KeyEvent-class.html)
that triggered the callback in the first place. The second is a set of the currently pressed
[`LogicalKeyboardKey`](https://api.flutter.dev/flutter/services/LogicalKeyboardKey-class.html)s.

The returned value should be `true` to allow the continuous propagation of the key event among other
components. To not allow any other component to receive the event, return `false`.

Flame also provides a default implementation called `KeyboardListenerComponent` which can be used
to handle keyboard events. Like any other component, it can be added as a child to a `FlameGame`
or another `Component`:

For example, imagine a `PositionComponent` which has methods to move on the X and Y axis,
then the following code could be used to bind those methods to key events:

```dart
add(
  KeyboardListenerComponent(
    keyUp: {
      LogicalKeyboardKey.keyA: (keysPressed) { ... },
      LogicalKeyboardKey.keyD: (keysPressed) { ... },
      LogicalKeyboardKey.keyW: (keysPressed) { ... },
      LogicalKeyboardKey.keyS: (keysPressed) { ... },
    },
    keyDown: {
      LogicalKeyboardKey.keyA: (keysPressed) { ... },
      LogicalKeyboardKey.keyD: (keysPressed) { ... },
      LogicalKeyboardKey.keyW: (keysPressed) { ... },
      LogicalKeyboardKey.keyS: (keysPressed) { ... },
    },
  ),
);
```


### KeyboardCallbacks

Add the `KeyboardCallbacks` mixin to any `Component`, including the `FlameGame` itself, to receive
keyboard events while the game has focus. It adds three callbacks, each receiving its own event
type:

- `onKeyPress(KeyPressEvent)` when a key is pressed down.
- `onKeyHold(KeyHoldEvent)` repeatedly while a key is held down, at the OS's repeat rate.
- `onKeyRelease(KeyReleaseEvent)` when a key is released.

All three extend `KeyboardEvent`, which carries the `logicalKey` and `physicalKey` of the key
stroke, the `keysPressed` at the time, and helpers such as `isShiftPressed`, `isControlPressed`,
`isAltPressed`, `isMetaPressed` and `isCapsLockOn`. Press and hold events also carry the
`character` the key stroke produced, if any. The original Flutter
[`KeyEvent`](https://api.flutter.dev/flutter/services/KeyEvent-class.html) is available as `raw`.

```dart
class Player extends PositionComponent with KeyboardCallbacks {
  @override
  void onKeyPress(KeyPressEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.space) {
      event.isShiftPressed ? jumpHigher() : jump();
    }
  }
}
```

To handle every kind of key event in one place, override `onKeyboardEvent(KeyboardEvent)` instead.
Its default implementation is what calls the three callbacks above, so overriding it without
calling `super` means they are no longer called.

Unlike tap events, keyboard events have no position, so they are delivered to **every**
`KeyboardCallbacks` component (or game) by default. A component can opt to set
`event.continuePropagation = false` to stop the event from reaching the components after it.
Components that use `IgnoreEvents` with `ignoreEvents` set to true, and all their descendants,
don't receive keyboard events.


### Controlling focus

On the widget level, it is possible to use the
[`FocusNode`](https://api.flutter.dev/flutter/widgets/FocusNode-class.html) API to control whether
the game is focused or not.

`GameWidget` has an optional `focusNode` parameter that allow its focus to be controlled externally.
The `focusNode` can be changed while the game is running, for example to keep one node per game
when several games are shown in the same `GameWidget`. If the old node had the focus, the new one
takes it over. `GameWidget` only disposes the node that it creates itself, so a `focusNode` that you
pass has to be disposed by you.

By default `GameWidget` has its `autofocus` set to true, which means it will get focused once it is
mounted, and again whenever its `game` is replaced by a new one. To override that behavior, set
`autofocus` to false.

For a more complete example, see the
[keyboard input example](https://github.com/flame-engine/flame/blob/main/examples/lib/stories/input/keyboard_example.dart).
