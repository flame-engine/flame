# Flame CLI command reference

Every command except `run` takes `--json`. The commands that talk to the game take `--instance`, the
name of a running instance as listed by [status](#status), for one that was not started last, and
`--uri` (`-u`) for a game that was not started with `flame run`. They also take `--game` (`-g`), the
id or the type of one of the [games](#games) when the app has several, as does `reload` with
`--merge`.


## create

`flame create <directory>` creates a new game.

- `--project-name`: The Dart package name, the name of the directory by default.
- `--org`: The organization in reverse domain name notation, `com.example` by default.
- `--description`: The description in the `pubspec.yaml`.
- `--template` (`-t`): `simple`, `basics` (default) or `example`.
- `--platforms`: A comma separated list such as `macos,web`, all platforms by default.
- `--packages`: Additional Flame packages, for example `flame_audio,flame_tiled`.
- `--flame-version`: A version constraint for `flame` instead of the newest version.
- `--agents`: The agents to install the Flame skills for, a comma separated list of `claude`,
  `cline`, `copilot`, `cursor`, `opencode` and `generic` (`.agents/skills`), `claude,generic` by
  default.
- `--no-skills`: Don't install the Flame skills.
- `--overwrite`: Replace the files of an existing game in the directory.

JSON result: `name`, `path`, `template` and `skills`, the directories of the installed skills.


## run

`flame run [--instance <name>] [flutter run arguments]` runs `flutter run` and writes the VM Service
URI, the control port and the log to `.dart_tool/flame` in the project root. The instance is named
after its device by default, with a number when that name is taken. It has no `--json`. Never pass
`--machine` on to `flutter run`: `flame run` controls `flutter run` through its terminal input,
which `--machine` replaces with JSON requests, so `reload`, `restart` and `stop` stop working. Use
the `--json` output of the other commands instead.


## reload and restart

`flame reload` hot reloads and `flame restart` hot restarts a game started with `flame run`, and
wait for the result.

- `--instance`: The name of a specific `flame run`.
- `--port` (`-p`): The control port of a specific `flame run`, instead of its name.
- `--merge` (`-m`), `reload` only: Also apply changes to constructors and `onLoad` methods to the
  live components, as a three way merge between two shadows with the old code, one with the new
  code and the live game.
- `--keep-runtime`, with `--merge`: Keep the live value when it and the code both changed.

JSON result: `ok`, `message` and the `output` lines of `flutter run`. With `--merge` there is also
a `merge` field with the lists `updated`, `added`, `removed`, `conflicts`, `skipped` and
`warnings`. A failed reload exits with `70` and has the compile errors in `output`.


## stop

`flame stop` stops a game started with `flame run` and waits until `flutter run` has exited. Takes
`--instance` and `--port`. Exits with `69` when no game is running and with `70` when `flutter run`
did not exit within two minutes.


## status

`flame status` exits with `0` only when the game runs and can be reached, or the app shows its
widgets without having created a game, and with `69` otherwise. Takes `--instance`, `--port` and
`--uri`. Without them it also lists all the running instances.

JSON result: `running`, `name`, `device`, `projectDirectory`, `controlPort`, `processId`,
`vmServiceUri`, `reachable`, `paused` and an `error` when it is not running or not reachable. The
`instances` have the same fields, and whether each one is the `current` one.


## logs

`flame logs` prints the output of the `flutter run` that `flame run` started.

- `--lines` (`-n`): The number of lines from the end, 100 by default.
- `--instance`: The instance to print the log of, also after it has stopped.
- `--follow` (`-f`): Keep printing new output until the game stops. Not combinable with `--json`.

JSON result: the `path` of the log and its last `lines`.


## devtools

`flame devtools` enables the Flame extension in `devtools_options.yaml` and opens the Flutter
DevTools for the game. It keeps serving until stopped with `Ctrl+C`.

- `--no-launch-browser`: Only print the URL.

With `--json` it prints the `dart devtools --machine` events, one JSON object per line.


## games

`flame games` lists the games of the app. The other commands go to the current one, which is the
game that was shown last and is still attached, unless they are given `--game`.

JSON result: the `games`, each with `id`, `type`, `size` as `[width, height]` or `null`, `attached`
and `current`.


## snapshot

`flame snapshot` renders the game, through the camera, to a PNG image and prints its absolute path.

- `--output` (`-o`): The file to write, `flame_snapshot.png` by default.
- `--pixel-ratio` (`-p`): Render in a higher resolution, for example `2`.
- `--component` (`-c`): The id of one component to render with its children, without the camera.
- `--app`: Render the whole app with its Flutter widgets, such as overlays and dialogs, also when no
  game is shown. Only combinable with `--output`, `--pixel-ratio` and `--max-size`.
- `--world` (`-w`): Render the whole world, also the parts outside of the camera.
- `--rect` (`-r`): Render this part of the world, as `x,y,width,height` in world coordinates.
- `--max-size` (`-m`): The longest side of the image in pixels. The pixel ratio is lowered to fit,
  and the new pixel ratio is printed.
- `--annotate` (`-a`): Outline and label every visible position component with its id and type,
  and print each box as `x,y,width,height` in image pixels.
- `--filter` (`-f`): A case insensitive regular expression on the type, to only annotate the
  matching components. Needs `--annotate`.

JSON result: `path`, `width`, `height`, `pixelRatio`, `bytes`, and with `--annotate` the
`annotations`, each with `id`, `name` and `box` as `[x, y, width, height]`.


## tree

`flame tree` prints the component tree with the id and the non default attributes of every
component.

- `--filter` (`-f`): A case insensitive regular expression on the type. Shows the matches with
  their ancestors and children.
- `--depth` (`-d`): The number of levels below the game to show.

JSON result: the root node, or `null` when nothing matches. Every node has `id`, `name`,
`toString`, `attributes` and `children`.


## inspect

`flame inspect <id>` prints the type, id, parent, number of children, `debugMode`, priority and
`toString` of a component, and for a `PositionComponent` also its position, size, angle, scale and
anchor. After that come the properties that the game has registered with
`DevToolsService.instance.registerInspector`, grouped by the title of their section.

JSON result: the same fields, with the properties in `sections`. Every section has a `title` and
`properties`, each with `name`, `type`, `value` and `editable`, or an `error`. A property whose
getter threw has an `error` instead of the `value`.


## set

`flame set <id> [options]` changes a component and prints its details afterwards.

- `--position`: As `x,y`.
- `--size`: As `width,height`.
- `--angle`: In radians.
- `--scale`: As `x,y`, or one number for both.
- `--anchor`: A name like `center` or `bottomRight`, or `x,y` between 0 and 1.
- `--priority`: The render priority, the only one of the above that works on any component.
- `--property` (`-p`): A property that the game has registered, as `name=value`, for example
  `health=5`, `velocity=10,20`, `state=running` or `tint=#FF00AA00`. Can be repeated.
- `--property-null`: The name of a property to set to null. Can be repeated.

When a name isn't unique the command fails with `65` and lists what to use instead, like
`Player/health`, or `registered/Position/position` and `built-in/Position/position`.


## camera

`flame camera` prints the position, zoom and visible part of the world of the camera, after changing
it when options are given. Moving it makes it stop following a component.

- `--position`: Move to this position in the world, as `x,y`.
- `--component` (`-c`): Move to a component, by id or key, with `--anchor` (`-a`) for another point
  than its center.
- `--zoom` (`-z`): The zoom level.
- `--camera`: The id or key of the camera, the camera of the game by default.

JSON result: `id`, `name`, `position`, `zoom`, `angle`, `visibleWorldRect` as
`[x, y, width, height]`, `following` and `stoppedFollowing`.


## pause, resume and step

`flame pause` and `flame resume` pause and resume the game loop. `flame step` pauses the game when
it runs and advances it.

- `--frames` (`-n`): The number of frames to advance.
- `--time` (`-t`): The seconds that pass in each frame, a sixtieth of a second by default.

JSON result: `paused`, and for `step` also `frames`, `frameTime`, `totalTime` and `wasPaused`.


## debug

`flame debug [on|off]` shows or changes the debug rendering of hitboxes and bounds. Without an
argument it prints the current state.

- `--component`: Change only this component instead of the whole game.

JSON result: `debugMode` and the `component` it applies to, or `null` for the whole game.


## overlays and overlay

- `flame overlays`: Lists the registered overlays and which ones are shown. JSON result:
  `overlays` and `active`.
- `flame overlay show <name>` and `flame overlay hide <name>`: Show or hide one overlay.
- `flame overlay only <name>`: Show one overlay and hide all the others.


## widgets

`flame widgets` lists the texts, buttons and text fields that the app shows around and on top of the
game, also when there is no game. Positions are in logical pixels from the top left of the app.

- `--text`: A text or label, without regard to case. A part of it is enough if no widget has exactly
  this text, unless `--exact` is given.
- `--key`: The value of the `ValueKey`.
- `--type`: The type, for example `FilledButton`. With `--text`, the text can be within the widget.
- `--id`: The id from an earlier list.
- `--off-screen`: Also list the widgets that are scrolled out of view.

JSON result: the `widgets`, each with `id`, `kind` (`text`, `button`, `field` or `widget`), `type`,
`position`, `size`, `visible` and `hittable`, and when they apply `key`, `text`, `label`, `value`,
`enabled`, `checked`, `selected` and `focused`.


## widget

- `flame widget tap` with the options of [widgets](#widgets) taps a widget, which is scrolled into
  view if needed. `--index` chooses between several matches, counted from 0.
- `flame widget tap <x,y>` taps a position in the app, as in `flame snapshot --app`.
- `flame widget enter <text>` replaces the content of the focused text field, or of the one with
  `--label` (its label, hint or placeholder), `--key`, `--id` or `--index`. `--submit` (`-s`)
  presses the action button of the keyboard afterwards.

Fails with `65` when no widget or several widgets match, or when the widget is disabled or covered.

JSON result: the `widget`, and for a tap its `position`.


## eval

`flame eval '<expression>'` evaluates a Dart expression in the running app and prints the result.
`game` is the current game. `await` is not supported. Exits with `65` when the expression does not
compile and with `70` when it throws, except on the web, where the error is printed as the result.

- `--library` (`-l`): The URI of the library whose names can be used, by default the one with
  `main`.

JSON result: `type` and `value`, which is a string for all but numbers, booleans and `null`.


## input

Positions are canvas coordinates, or world coordinates with `--world`. A component is given by its
id or by the name of its `ComponentKey`, has to be a visible `PositionComponent`, and is targeted at
its center by default.

- `flame input tap <x,y>` or `flame input tap --component <id or key>`, with `--anchor` for
  another point of the component, as a name like `topLeft` or as `x,y` between 0 and 1.
- `flame input drag <from x,y> <to x,y>`, where either end can be replaced with
  `--from-component` or `--to-component`, with `--from-anchor` and `--to-anchor`.
- `flame input pinch <x,y>` or `--component`, with at least one of `--scale`, `--rotation` (`-r`, in
  radians) and `--move <x,y>`.
- `flame input scroll <x,y> --by <x,y>` or `--component`, in logical pixels, where positive numbers
  scroll to the right and down.
- `flame input key <name>`, where the name is a `LogicalKeyboardKey` constant such as `space`,
  `enter`, `escape`, `arrowLeft`, `a` or `digit1`. `--down` holds the key and `--up` releases it.
  Keys reach games with `HasKeyboardHandlerComponents` or `KeyboardEvents`.

Options of `drag` and `pinch`:

- `--duration` (`-d`): The seconds that it takes. It then ends with a velocity. By default all the
  events are sent at once.
- `--steps` (`-s`): The number of updates, 10 by default, or 60 per second with `--duration`.

Options of `tap`, `drag`, `pinch` and `scroll`:

- `--world` (`-w`): The positions are in the world and have to be visible through the camera.
- `--camera`: With `--world`, the id or key of another camera.
- `--hit-test`: Fail with `65` without sending anything when a widget covers the game there. Without
  it the input is sent anyway, with a warning and with the widget as `blockedBy` in the JSON result.

Fails with `65` when no component handles the input or the target is not visible.


## wait

Blocks until a condition holds. Exits with `75` on timeout and `69` when the game stops.

- `flame wait component <type pattern>`: A component whose type matches the case insensitive
  regular expression exists. Use `^Enemy$` to not also match `EnemyBullet`.
  - `--id`: Only this component, the type pattern can then be left out.
  - `--where` (`-w`): A comparison like `"position.x > 100"` on `position.x`, `position.y`,
    `size.x`, `size.y`, `scale.x`, `scale.y`, `angle` or `priority`, with `<`, `<=`, `>`, `>=`,
    `==` or `!=`. Can be repeated, and all of them have to hold. Also compares the properties that
    the game has registered, by `name` or `Section/name`: `"health <= 0"`, `"velocity.x > 0"`,
    `"state == running"`, `"tint == null"`, `"nickname == \"\""`. Only numbers have an order.
- `flame wait widget`: A visible widget that matches `--text`, `--key`, `--type` or `--id` exists,
  with the options of [widgets](#widgets).
- For `component` and `widget`:
  - `--count` (`-n`): Exactly this number match.
  - `--at-least`: At least this number match.
  - `--gone`: None match.
- `flame wait overlay <name>`: The overlay is shown, or with `--hidden` hidden.
- `flame wait paused` and `flame wait resumed`: The game loop is paused or running.

Shared options:

- `--timeout` (`-t`): Seconds to wait, 10 by default. `0` checks once.
- `--interval` (`-i`): Seconds between checks, `0.2` by default.


## diff

`flame diff <first.png> <second.png>` compares two images and reports the share of differing
pixels and their bounding rectangle.

- `--output`: Write the differing pixels in red on top of a dimmed second image.
- `--threshold` (`-t`): How much a color channel may differ, from 0 to 255, before a pixel counts.
- `--exit-code`: Exit with `1` when the images differ.

JSON result: `identical`, `differingPixels`, `totalPixels`, `percentage`, `bounds` with `left`,
`top`, `width` and `height` or `null`, and `output`.
