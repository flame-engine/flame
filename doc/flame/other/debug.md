# Debug features


## FlameGame features

Flame provides some debugging features for the `FlameGame` class. These features are enabled when
the `debugMode` property is set to `true` (or overridden to be `true`).
When `debugMode` is enabled, each `PositionComponent` will be rendered with their bounding size, and
have their positions written on the screen. This way, you can visually verify the components
boundaries and positions.

Check out this [working example of the debugging features of the `FlameGame`](https://github.com/flame-engine/flame/blob/main/examples/lib/stories/components/debug_example.dart).


## Devtools extension

If you open the [Flutter DevTools](https://docs.flutter.dev/tools/devtools/overview), you will see a
new tab called "Flame". This tab will show you information about the current game, for example a
visualization of the component tree, the ability to play, pause and step the game, information
about the selected component, and more.

The extension talks to the game through
[service extensions](https://api.flutter.dev/flutter/dart-developer/registerExtension.html) that
Flame registers when a `FlameGame` is created in debug mode. Other tools can call the same service
extensions through the Dart VM Service. The [Flame CLI](cli.md) uses them to take snapshots of a
running game from the terminal, which is also useful for scripts and AI coding agents.

The component tree and the selected component are kept up to date while the game runs: the selected
component is refreshed about every 100 ms and the tree about every second. Expanded nodes, the
selection and the scroll position are kept when the tree is refreshed, and a field that you are
editing isn't overwritten. The "Live" switch in the header of the tree turns the updates off, and
the refresh button next to it refreshes the tree once.

If a selected component has a behavior tree, because it uses the `HasBehaviorTree` mixin of
[flame_behavior_tree](../../bridge_packages/flame_behavior_tree/flame_behavior_tree.md#debugging),
the extension also shows the tree, with what each of its nodes is doing, and the contents of its
blackboard.

For a selected `PositionComponent`, the extension also shows a form with its position, size, angle,
scale and anchor. The angle is shown and edited in degrees, while the game keeps using radians.
Dragging the label of a position, size, angle or scale field to the left or right changes its value
while you drag, by 1 per logical pixel, or 0.01 for the scale. The priority, which every component
has, can be dragged in the same way. The anchor is shown as a 3x3 grid of the nine predefined
anchors, from `topLeft` to `bottomRight`, with the current one highlighted and its name written next
to the grid. Clicking a cell changes the anchor of the component in the running game. For a custom
anchor, no cell is highlighted and its value, for example `Anchor(0.2, 0.3)`, is shown next to the
grid; clicking a cell replaces it with that predefined anchor.

If a selected component is a `TextComponent`, the extension also shows its text in a field. Editing
the field changes the text in the running game, also while the game is paused.

A component with `HasVisibility` or `HasPaint` also has a "Rendering" section, with a "Visible"
checkbox for `HasVisibility` and an "Opacity" field from 0 to 1 for `HasPaint`. Unchecking
"Visible" hides the component and its children, and the opacity changes the paint of the component
but not its children. Both apply to the running game, also while it is paused.

Hovering the label of a field shows a tooltip that describes the property, for example that the
position is the position of the anchor relative to the parent, that a negative scale flips the
component, and that a component with a higher priority is rendered on top of its siblings.


### Component inspectors

Your game, or a package that is built on top of Flame, can show its own properties for a selected
component. Register an inspector, which is a function that returns an `InspectorSection` for the
components that it applies to and null for all others:

```dart
import 'package:flame/devtools.dart';
import 'package:flutter/foundation.dart';

void main() {
  if (kDebugMode) {
    DevToolsService.instance.registerInspector((component) {
      if (component is! Player) {
        return null;
      }
      return InspectorSection(
        title: 'Player',
        properties: [
          DoubleProperty(
            'speed',
            description: 'How fast the player runs, in pixels per second.',
            get: () => component.speed,
            set: (value) => component.speed = value,
            min: 0,
          ),
          BoolProperty(
            'isInvincible',
            label: 'Invincible',
            get: () => component.isInvincible,
            set: (value) => component.isInvincible = value,
          ),
          EnumProperty(
            'state',
            values: PlayerState.values,
            get: () => component.state,
            set: (value) => component.state = value,
          ),
          // The tint can be null.
          ColorProperty.nullable(
            'tint',
            get: () => component.tint,
            set: (value) => component.tint = value,
          ),
          // Without a setter the property is read-only.
          IntProperty('health', get: () => component.health),
        ],
      );
    });
  }

  runApp(GameWidget(game: MyGame()));
}
```

The sections are shown below the built-in ones, which use the same API, in the order that the
inspectors were registered, and all of them are refreshed together. A property is shown with a field
that fits its type:

- `DoubleProperty` and `IntProperty`: A number field that keeps the value from `min` to `max`, if
  they are set. The label can be dragged to change the value, for a `DoubleProperty` by `step` per
  logical pixel, which is 1 by default.
- `BoolProperty`: A checkbox.
- `StringProperty`: A text field.
- `Vector2Property`: A number field for each coordinate, whose labels can be dragged by `step`. The
  `xLabel` and `yLabel` replace the labels `X` and `Y`, for example with `Width` and `Height`, and
  the `xDescription` and `yDescription` are shown as their tooltips.
- `AnchorProperty`: The grid of predefined anchors.
- `EnumProperty`: A dropdown with the names of the `values`, which are the only ones that it can be
  set to.
- `ColorProperty`: A swatch and a text field with the color as `#AARRGGBB`, where `AA` is the alpha.

The value of a property can't be null, unless it is created with the `nullable` method of its type,
which takes the same arguments but with a `get` and `set` that handle null. An editable nullable
property has a button that sets it to null, or to a value that can then be edited if it is null. In
the dropdown of an enum, null is one of the choices instead.

The `label` replaces the name of the property in the extension, and the `description` is shown as a
tooltip. If a section only has one property, and its label is the same as the title, the text is only
shown once. A setter can be asynchronous, the value is then read again when it completes.

The titles of the sections that are registered for a component, and the names of the properties in a
section, have to be unique, otherwise an error is shown in the section. A title can be the same as
the one of a built-in section, like "Position", both sections are shown then. If an inspector
throws, the error is shown in its section and the other sections keep working, and if a getter
throws, the error is shown for that property only. Inspectors are called many times per second while
a component is selected, so they should be fast and not have side effects.


### Service extensions

If you want to build your own tooling, these are the service extensions that the DevTools
extension and the CLI use. They are only available in debug mode and they are called on the
isolate that runs the game. Every `id` parameter is the `hashCode` of a component.

- `ext.flame_devtools.getGameSnapshot`: Renders the whole game. It takes an optional `pixelRatio`
  parameter and returns `snapshot` (a base64 encoded PNG image), `width` and `height`. With
  `world` set to `true` the world is rendered directly instead of through the camera, and with
  `rect` given as `x,y,width,height` in world coordinates only that part of the world is rendered.
  The response also holds the `pixelRatio` that the image was rendered with, which is lower than
  the requested one when the optional `maxSize` parameter, the maximum length in pixels of the
  longest side of the image, would otherwise be exceeded. With `annotate` set to `true` the
  outlines of the visible position components are drawn on the image with their id and type, and
  `annotations` lists them with their `id`, `name` and `box`, as `[x, y, width, height]` in the
  pixel coordinates of the image. The optional `annotationFilter` is a regular expression that is
  matched case insensitively against the type to only annotate some components.
- `ext.flame_devtools.getComponentSnapshot`: Renders a single component. It takes the `id` of the
  component and an optional `pixelRatio` parameter, and returns `snapshot` (a base64 encoded PNG
  image), `width`, `height` and `pixelRatio`. It takes the same `maxSize`, `annotate` and
  `annotationFilter` parameters as `getGameSnapshot`. It responds with an invalid parameters error
  if no component with that id was found.
- `ext.flame_devtools.getComponentTree`: Returns the `component_tree`, where every node has an
  `id`, a `name`, the `toString` of the component, its `attributes` and its `children`. The
  attributes are the `priority` of the component, for a `PositionComponent` also its `position`,
  `size`, `angle`, `scale` and `anchor`, and for a `TextComponent` also its `text`. A component
  with `HasVisibility` also has `isVisible`, and a component with `HasPaint` also has the
  `opacity` of its paint.
- `ext.flame_devtools.getComponentInfo`: Returns the same fields as a tree node for the component
  with the given `id`, without the children, and additionally the id of its `parent`, its
  `childCount` and its `debugMode`.
- `ext.flame_devtools.getBehaviorTree`: Describes the behavior tree of the component with the given
  `id`. It is registered by `flame_behavior_tree`, so it only exists in games that have a component
  with `HasBehaviorTree`. It returns `hasBehaviorTree`, which is false for a component without a
  tree. Otherwise it also returns the `tickInterval`, the `status` that the tree returned last, the
  `tree` with for every node its `type`, optional `name`, `status`, `isRunning` and `children`, and
  the `blackboard` as a list of `key` and `value` strings.
- `ext.flame_devtools.getPositionComponentAttributes` and
  `ext.flame_devtools.setPositionComponentAttributes`: Read and change the attributes of a
  `PositionComponent`. Setting takes the `id`, an `attribute` (`x`, `y`, `width`, `height`,
  `angle`, `scaleX`, `scaleY`, `anchor` or `priority`) and the `value` as a string. The
  `priority` can be set on any component.
- `ext.flame_devtools.setComponentText`: Changes the text of the `TextComponent` with the given
  `id` to the `text` parameter. An empty `text` is valid, but a missing one responds with an
  invalid parameters error. The game is repainted, so that the new text is visible while it is
  paused.
- `ext.flame_devtools.setComponentRendering`: Changes how the component with the given `id` is
  rendered. It takes an `attribute` and its `value` as a string: `isVisible` (`true` or `false`)
  for a component with `HasVisibility`, or `opacity` (a number from 0 to 1) for a component with
  `HasPaint`. Any other value, or a component without the mixin, responds with an invalid
  parameters error. The game is repainted, so that the change is visible while it is paused.
- `ext.flame_devtools.getComponentInspectors`: Returns the `sections` that the built-in and the
  registered [inspectors](#component-inspectors) return for the component with the given `id`. Every
  section has a `title` and its `properties`, or an `error` instead of the properties if the
  inspector threw, or if the title or the name of a property isn't unique. See [](#inspector-json)
  for the format of a property.
- `ext.flame_devtools.setComponentInspectorProperty`: Changes a property from an inspector. It takes
  the `id` of the component, the title of the `section`, the name of the `property` and the `value`
  as a string. For a built-in section `builtIn` has to be `true`, otherwise only the registered
  sections are searched, since those can have the same titles. A `vector2` is set with `x,y`, where
  a coordinate that is left out, like in `10,`, keeps its value. An `enum` is set with the name of a
  value and a `color` with `#AARRGGBB`. A property that is `nullable` is set to null with `is_null`
  set to `true`, instead of the `value`, so that it is different from an empty string or the text
  `null`. An unknown section or property, a read-only property, an invalid value, or a setter that
  throws responds with an invalid parameters error. The game is repainted, so that the change is
  visible while it is paused.
- `ext.flame_devtools.getPaused`, `ext.flame_devtools.setPaused` and `ext.flame_devtools.step`:
  Read and change whether the game loop is paused, and step a paused game by `step_time` seconds.
- `ext.flame_devtools.getTimeScale` and `ext.flame_devtools.setTimeScale`: Read and change the
  `time_scale` of the running game loop, which has to be positive. It is multiplied with a time
  scale that the game sets itself, and doesn't apply to a step.
- `ext.flame_devtools.setRandomSeed`: Seeds the `randomFallback` of Flame and then the game with the
  integer `seed`. It fails if the game doesn't have the `HasRandomSeed` mixin.
- `ext.flame_devtools.getDebugMode` and `ext.flame_devtools.setDebugMode`: Read and change the
  `debug_mode` of the whole game, or of a single component when an `id` is given.
- `ext.flame_devtools.getOverlays`: Returns the registered `overlays` and the `active` ones.
- `ext.flame_devtools.setOverlay`: Shows or hides the `overlay` with the given name depending on
  the `active` parameter.
- `ext.flame_devtools.navigateToOverlay`: Shows the `overlay` with the given name and hides all
  the others.
- `ext.flame_devtools.tap`: Taps the game at `x`, `y` in canvas coordinates, through the tap
  dispatcher of the game.
- `ext.flame_devtools.drag`: Drags across the game from `fromX`, `fromY` to `toX`, `toY` in canvas
  coordinates, with `steps` updates in between. With a `duration` in seconds the updates are spread
  over that time, and the drag ends with the velocity that it had.
- `ext.flame_devtools.pinch`: Pinches with two fingers around `x`, `y` in canvas coordinates, with
  the `scale`, the `rotation` in radians and the movement `moveX`, `moveY`, and with `steps` and
  `duration` like for a drag.
- `ext.flame_devtools.scroll`: Scrolls by `deltaX`, `deltaY` at `x`, `y` in canvas coordinates.
- `ext.flame_devtools.key`: Delivers the `key` with the given name to the `onKeyEvent` of the
  game, where `action` is `press`, `down` or `up`.
- `ext.flame_devtools.getComponentCanvasPosition`: Returns the `x`, `y` in canvas coordinates of
  the `anchor` (the center by default) of the `PositionComponent` with the given `id`, or with
  the `ComponentKey` named `key`, through the camera that shows it. It fails if the component is
  not visible on the canvas.
- `ext.flame_devtools.getWorldCanvasPosition`: Returns the `x`, `y` in canvas coordinates of the
  position `x`, `y` in the world, through the camera of the game or the `camera` with the given id
  or key. It fails if the position is not visible on the canvas.
- `ext.flame_devtools.getCamera` and `ext.flame_devtools.setCamera`: Read and change the `position`
  and `zoom` of the camera of the game, or of the `camera` with the given id or key. The camera is
  moved to `x`, `y`, or to the `anchor` of the component with the given `id` or `key`, and stops
  following a component when it is moved.
- `ext.flame_devtools.getGames`: Returns the `games` of the app, each with its `id`, `type`, `size`
  (or null before the first layout), whether it is `attached` to a `GameWidget` and whether it is
  the `current` one.

The `tap`, `drag`, `pinch` and `scroll` requests are sent straight to the game, and respond with
the widget on top of the game that a real touch would have gone to as `blockedBy`, or null. With
`hitTest` set to `true` they fail without sending anything in that case.

If you have multiple games in your app, the DevTools show the one whose `GameWidget` was shown
last, and go back to the last one that is still attached when it is removed. Call
`DevToolsService.initWithGame` to show another one, which lasts until the next game is shown. The
service extensions of Flame itself also take a `game` parameter, with the id or the type of the
game that the request is for.

Your own packages can add service extensions in the same way, by extending `DevToolsConnector`
and registering it with `DevToolsService.instance.registerConnector`. The service extensions of a
connector are registered when it is created, so make sure that you create it only once. Register
them with `registerGameExtension` to support the `game` parameter.


#### Inspector JSON

This is an example of a response from `ext.flame_devtools.getComponentInspectors`:

```json
{
  "id": 123,
  "sections": [
    {
      "title": "Priority",
      "properties": [
        {
          "name": "priority",
          "type": "int",
          "value": 0,
          "editable": true,
          "label": "Priority",
          "description": "The order of the component among its siblings."
        }
      ],
      "builtIn": true
    },
    {
      "title": "Player",
      "properties": [
        {
          "name": "speed",
          "type": "double",
          "value": 120.0,
          "editable": true,
          "description": "How fast the player runs, in pixels per second.",
          "min": 0.0
        },
        {
          "name": "state",
          "type": "enum",
          "value": "running",
          "editable": true,
          "values": ["idle", "running", "jumping"]
        },
        {
          "name": "tint",
          "type": "color",
          "value": null,
          "editable": true,
          "nullable": true
        },
        {"name": "health", "type": "int", "value": 3, "editable": false},
        {
          "name": "level",
          "type": "int",
          "error": "Bad state: Not loaded",
          "editable": false
        }
      ]
    },
    {"title": "Inventory", "error": "Bad state: No element"}
  ]
}
```

- `builtIn` is `true` for the sections that are built into Flame, which come first, and it is left
  out for the ones that are registered. The built-in sections are `Priority`, for a
  `PositionComponent` also `Position`, `Size`, `Angle` (in degrees), `Scale` and `Anchor`, for a
  `TextComponent` also `Text`, and for a component with `HasVisibility` or `HasPaint` also
  `Rendering`.
- `type` is `double`, `int`, `bool`, `string`, `vector2`, `anchor`, `enum` or `color`.
- `value` is `[x, y]` for a `vector2` and the name for an `anchor`, like `center` or
  `Anchor(0.2, 0.3)`. Numbers that JSON doesn't have are strings, like `"NaN"`.
- `value` is the name for an `enum`, and the `values` are the names that it can be set to.
- `value` is `#AARRGGBB` for a `color`, like `#80FF0000` for a red that is half transparent. It has
  two hexadecimal digits each for alpha, red, green and blue in the sRGB color space, so a color
  with more precision or from a wider color space is rounded to the closest one.
- `nullable` is `true` if the property can be null, and left out otherwise. The `value` is `null`
  when the property is null.
- If the getter of a property threw, there is an `error` and no `value`.
- `label`, `description`, `min` and `max`, `step` for a `double` or a `vector2`, and `xLabel`,
  `yLabel`, `xDescription` and `yDescription` for a `vector2`, are only there if they are set.
- If the inspector threw before it returned a section, the title is `Failed inspector`.


## FPS

The FPS reported from Flame might be a bit lower than what is reported from for example the Flutter
DevTools, depending on which platform you are targeting. The source of truth for how many FPS your
game is running in should be the FPS that we are reporting, since that is what our game loop is
bound by.


### FpsComponent

The `FpsComponent` can be added to anywhere in the component tree and will keep track of how many
FPS that the game is currently rendering in. If you want to display this as text in the game, use
the [](#fpstextcomponent).


### FpsTextComponent

The `FpsTextComponent` is simply a [TextComponent] that wraps an `FpsComponent`, since you most
commonly want to show the current FPS somewhere when the `FpsComponent` is used.


[TextComponent]: ../rendering/text_rendering.md#textcomponent


### ChildCounterComponent

`ChildCounterComponent` is a component that renders the number of children of
type `T` from a component (`target`) every second.
So for example, the following will render the number of `SpriteAnimationComponent` that are
children of the game `world`:

```dart
add(
  ChildCounterComponent<SpriteAnimationComponent>(
    target: world,
  ),
);
```


### TimeTrackComponent

This component allows developers to track time spent inside their code. This can be useful for
performance debugging time spent in certain parts of the code.

To use it, add it to your game somewhere (since this is a debug feature, we advise to only add the
component in a debug build/flavor):

```dart
add(TimeTrackComponent());
```

Then in the code section that you want to track time, do the following:

```dart
void update(double dt) {
  TimeTrackComponent.start('MyComponent.update');
  // ...
  TimeTrackComponent.end('MyComponent.update');
}
```

With the calls above, the added `TimeTrackComponent` will render the elapsed time in
microseconds.
