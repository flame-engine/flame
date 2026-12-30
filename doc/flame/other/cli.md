# Flame CLI

The [flame_cli](https://pub.dev/packages/flame_cli) package provides the `flame` command, which
inspects and controls a Flame game that is running in debug mode, without having to open the
[DevTools](debug.md#devtools-extension).

This is useful for scripts, and for AI coding agents that want to see what the game currently looks
like. The agent can create a game with `flame create`, start it with `flame run`, take a snapshot
with `flame snapshot` and then read the PNG image:

```shell
flame create my_game
cd my_game
flame run -d macos
flame pause
flame snapshot --output snapshot.png
```

Every command except `run` and `mcp` also takes `--json`, which prints the result and any error as
JSON, see [using the CLI from scripts and agents](#using-the-cli-from-scripts-and-agents). Agents
that support MCP can use [flame mcp](#using-the-cli-as-an-mcp-server) instead of the terminal.


## Installation

The CLI is a pure Dart package, so it can be activated globally once and then used for all of your
projects:

```shell
dart pub global activate flame_cli
```

After that the `flame` command is available, as long as the pub cache `bin` directory is on your
`PATH`.

You can also add it as a development dependency of your project instead:

```shell
dart pub add dev:flame_cli
```

and then run it with `dart run flame_cli` instead of `flame`, for example
`dart run flame_cli snapshot`.


## Connecting to a game

The commands connect to the game through the Dart VM Service, so the game has to be running in
debug mode. The URI of the service contains a random secret, so it can't be guessed and has to come
from the tool that started the game.

The easiest way is to start the game with [flame run](#run) from your project directory. The other
commands then find the game on their own, as long as they are run from the project directory or
one of its subdirectories.

If you start the game in another way, for example from your IDE, pass the URI of the service to
the commands with the `--uri` (`-u`) option. `flutter run` prints it when the game has started:

```text
A Dart VM Service on macOS is available at: http://127.0.0.1:50300/abc123=/
```

Both the `http` URI above and the `ws` URI of the service are accepted. You can also let your IDE
write the URI to the same file that `flame run` uses, by adding
`--vmservice-out-file=.dart_tool/flame/vm_service_uri` to the arguments that it passes to
`flutter run`. The commands then find the game without `--uri`.


### Apps without a game on the screen

The commands also find an app that has not created a `FlameGame` yet, for example because it starts
with a menu or a login form. [snapshot](#snapshot) with `--app`, [widgets](#widgets),
[widget](#widget), `wait widget` and [eval](#eval) work there, so a script can get to the game on
its own. The commands that are about a game fail with `65` until one has been created, except for
[wait](#wait), which keeps waiting for it.

For this the CLI evaluates an expression in the app to set up its connection. That needs the
tool that started the app, `flame run`, `flutter run` or an IDE, to still be running. If the app is
not found, set the connection up in its `main` function instead:

```dart
import 'package:flame/devtools.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

void main() {
  if (kDebugMode) {
    DevToolsService.instance.ensureExtensions();
  }
  runApp(const MyApp());
}
```


### Several games in one app

An app can have more than one `FlameGame`, for example a main game and a small one that is used as
a decorative widget. The commands go to the current game, which is the one whose `GameWidget` was
shown last. When it is removed from the widget tree, the last one that is still attached becomes
the current game again. [games](#games) lists the games:

```shell
$ flame games
MyGame (id: 6126309) size 800,600, attached
PlanetGame (id: 501827364) size 120,120, attached, current
```

Pass `--game` (`-g`) with the id or the type of one of them to send a command to that game, whether
it is the current one or not. The option only applies to that command:

```shell
flame input tap 400,300 --game MyGame
flame snapshot --game 6126309
```

All the commands that talk to the game take it, as does `reload` together with `--merge`. The type
is matched exactly, without its type arguments, and if several games have it, the id is needed. The
errors that a game reports start with its type and id, so that it is clear which game a command
went to.

The current game can also be changed from the code of the app with `DevToolsService.initWithGame`,
which lasts until the next game is shown.


### Running several instances of one game

A running game is tied to its project, the closest directory with a `pubspec.yaml`. Games started
from different projects never interfere with each other, and that includes separate git checkouts
of the same game: the commands pick the game of the project they are run in.

You can also start the same project several times, for example to test on two devices at once or
to compare two builds of the game:

```shell
flame run -d macos
flame run -d chrome --instance web
```

Each of them is an instance with a name, which is the device that it runs on unless another name is
given with `--instance`. If the device is already the name of a running instance, a number is added,
for example `macos-2`. [status](#status) lists the instances:

```shell
$ flame status
...
Instances:
  macos (macOS) port 50312, reachable
  web (Chrome) port 50320, reachable, current
```

The commands go to the current instance, which is the one that was started last, in this case the
one in Chrome. When it is stopped, the one that was started before it becomes the current one again.
To reach a specific one, pass its name with `--instance` to any command that talks to a running
game:

```shell
flame snapshot --instance macos --output macos.png
flame reload --instance macos
flame logs --instance web
flame stop --instance macos
```

The name is matched without regard to case, and the name of the device works too when only one
instance runs on it. A script that drives several instances should name them and pass the name every
time, so that it never depends on which one was started last.

`--instance` chooses between running apps, while `--game` chooses between the games
[inside of one app](#several-games-in-one-app). They can be combined.

Instead of the name, the URI and the port that every `flame run` prints when it starts can be used,
with `--uri` for the commands that talk to the game and with `--port` for `reload`, `restart`,
`stop` and `status`. They can't be combined with `--instance`.

```{warning}
Builds of the same checkout share its `build` directory, and Flutter writes the
assets of some platforms to the same `build/flutter_assets` directory. When
several platforms are built or reloaded at the same time, one can overwrite the
files of another with files in a format that only works on its own platform. A
game in the browser can for example get shaders that were compiled for a phone,
and then fail with a `FormatException`. Use a separate checkout for each
platform, for example with `git worktree`, or run one platform at a time.
```


## Commands

Run `flame --help` to list the commands, and `flame help <command>` for the options of a
command.


### create

Creates a new Flame game, the same way `flutter create` creates a new Flutter app: without
questions, with sensible defaults, and with options to change them:

```shell
flame create my_game
cd my_game
flame run
```

It runs `flutter create` for the platform folders and the `pubspec.yaml`, writes the files of the
chosen template on top of it, replaces `flutter_lints` with `flame_lint`, and adds `flame` (and
`flame_test` when the template has tests) with `flutter pub add`, so that the game starts on the
newest versions. The result is a normal Flutter project that `flutter run`, your IDE and the other
`flame` commands all understand.

The game is also set up for AI coding agents. An `AGENTS.md` explains how to run, look at and play
the game with the `flame` command, and the [skills](https://dart.dev/ai/package-skills) that the
`flame` package ships are installed with `dart run skills@ get`. An `AGENTS.md` that already exists
is never replaced. If the skills can't be installed, for example because the chosen version of
`flame` doesn't have any, the game is still created and the command to try again is printed. Run
that command after upgrading Flame too, so that the skills match the new version.

These are the options:

- `--project-name`: The name of the game, a valid Dart package name. It defaults to the name of
  the output directory, so `flame create my_game` creates the package `my_game`.
- `--org`: The organization in reverse domain name notation, used for the bundle and package
  identifiers, `com.example` by default.
- `--description`: The description in the `pubspec.yaml`.
- `--template` (`-t`): The template to start from, see below. The default is `basics`.
- `--platforms`: The platforms to generate folders for, as a comma separated list such as
  `macos,web`, passed on to `flutter create`. All of them by default.
- `--packages`: Additional Flame packages to add, for example `--packages flame_audio,flame_tiled`.
- `--flame-version`: A version constraint for `flame`, for example `^1.30.0`, instead of the
  newest version.
- `--agents`: The AI coding agents to install the skills for, as a comma separated list of
  `claude`, `cline`, `copilot`, `cursor`, `opencode` and `generic`. The default is
  `claude,generic`, where `generic` is the `.agents/skills` directory that agents such as Codex
  and Antigravity read.
- `--no-skills`: Don't install the skills.
- `--overwrite`: Replace the files of a game that already exists in the output directory.

These are the templates:

- `simple`: The emptiest possible game, an empty `FlameGame` in a `GameWidget`, for starting from
  scratch.
- `basics`: The structure that most games start from, a world with a component that reacts to
  taps, and a test for it.
- `example`: A complete small game with a world, a camera, keyboard and tap input, collisions, a
  score in the viewport and tests, spread over a few files, to show how the pieces fit together.

Every template comes with `flame_lint` as its analysis options, and the games from the `basics`
and `example` templates pass `flutter analyze` and `flutter test` right after they are created.


### run

Runs the game with `flutter run`, and writes the URI of the Dart VM Service to
`.dart_tool/flame/vm_service_uri` in the project, so that the other commands can find the game:

```shell
flame run -d macos
```

All the arguments except for `--instance` are passed on to `flutter run`, and it works just like
`flutter run`, including the keys in the terminal such as `r` for hot reload and `q` to quit.
`--instance` gives this running instance a name, see [running several instances of one
game](#running-several-instances-of-one-game), and it is named after its device by default. Next to
the URI, `flame run` keeps two more files in `.dart_tool/flame`: `control_port`, through which the
[reload and restart](#reload-and-restart), [stop](#stop) and [status](#status) commands talk to it,
and `log`, which the [logs](#logs) command reads. These belong to the instance that was started
last, and every instance also has its own copies in the `instances` directory next to them. The URI
and the port are removed when the game is stopped, the log is kept. The `.dart_tool` directory is
ignored by version control in Flutter projects, so the files are never committed.

The files live in the root of the project, the closest directory with a `pubspec.yaml`, no matter
which subdirectory `flame run` was started from. That ties every running game to its project, and
the same project can be started several times, see
[running several instances of one game](#running-several-instances-of-one-game).

When an agent or a script starts the game with `flame run` in the background, the other commands
say that no running game was found until the game has started, so they can be retried until they
succeed, or the script can wait for [status](#status) to succeed. Since `flame run` reads the
terminal input like `flutter run` does, redirect its input from `/dev/null` when it runs in the
background of an interactive shell:

```shell
flame run -d macos < /dev/null > run.log 2>&1 &
```


### reload and restart

Hot reloads or hot restarts a game that was started with `flame run`, and waits for the result:

```shell
$ flame reload
Reloaded 1 of 1097 libraries in 71ms.
```

This is the same as pressing `r` or `R` in the terminal of `flame run`, but it can be done from
another terminal or from a script, and the command only returns when the reload is done. If the
reload fails, for example because of a compile error, the errors are printed and the command exits
with `70`, so an agent can fix the code and try again:

```shell
$ flame reload
lib/main.dart:19:44: Error: Expected ';' after this.
        paint: Paint()..color = Colors.orange
                                       ^^^^^^
Try again after fixing the above error(s).
```

Both commands take `--instance`, or `--port` (`-p`), to reach a specific `flame run` when several
were started from the same project, see
[running several instances of one game](#running-several-instances-of-one-game).

A hot reload swaps the code but keeps the state of the game, so a change to something that was
set when a component was created, such as a paint in its constructor or a position in `onLoad`,
is only visible after a hot restart, unless the reload is done with `--merge` as described below.
Changes to `update` and `render` methods show up right away. Component ids change with a
restart, so run `tree` again afterwards.


#### Merging the setup code into the live game

With `--merge` (`-m`), `flame reload` also applies the changes to the code that sets up the
components, while the components keep their state:

```shell
$ flame reload --merge
Reloaded 1 of 904 libraries in 56ms.
Updated:
  World #1 > Player #0 speed
  World #1 > RectangleComponent #1 _size
Added:
  World #1 > CircleComponent #1
```

To find out what the code declares, the game is paused and copies of it, called shadows, are
built with the constructor of the game class that takes no arguments: two with the old code before
the reload, and one with the new code after it. A shadow is loaded and mounted, but never shown or
updated. The fields of the components in the shadows and in the live game are then read through
the Dart VM Service and compared as a three way merge:

- A value that is the same in the old and the new shadow wasn't changed by the code, so the live
  value is kept, also when it changed while the game was running.
- A value that differs between the old and the new shadow was changed by the code, and is written
  to the live component. If the live value had changed too, the value from the code wins and the
  conflict is reported, or with `--keep-runtime` the live value is kept.
- A value that differs between the two old shadows isn't deterministic, for example because it is
  random, and is never written.
- Components that the new code declares and the live game doesn't have yet are added, and the ones
  that the code doesn't declare anymore are removed. Components that were added while the game
  was running, like a spawned bullet, are left alone.

A component counts as declared by its parent when it was added before the parent was mounted,
which covers the children that are passed to a constructor and the ones added in `onLoad`.
Declared components are matched with the live ones by their order, and between the old and the new
code like the lines of a text diff, so give components that are hard to tell apart a named
`ComponentKey`.

Since the shadows run the constructors and the `onLoad` methods of the game, skip side effects
like playing music in them by checking `isHotReloadShadow` on the game. Values that hold
references to other components inside of collections, and fields that can't be written, are
reported as skipped.

With several games in the app, `--game` selects the one that the changes are merged into, see
[several games in one app](#several-games-in-one-app).

With `--instance` or `--port`, the merge asks that `flame run` for the VM Service URI of its game.
With `--json`, the response of the reload has a `merge` field with the lists `updated`, `added`,
`removed`, `conflicts`, `skipped` and `warnings`.


### stop

Stops a game that was started with `flame run`, and waits until it has exited:

```shell
$ flame stop
Stopped the game.
```

This is the same as pressing `q` in the terminal of `flame run`. The command returns once
`flutter run` has exited and `flame run` has removed the URI and the port of the game, so the next
`flame run` can be started right away. It takes `--instance` and `--port` (`-p`) like [reload and
restart](#reload-and-restart). If no game is running it exits with `69`, and if `flutter run` does
not exit within two minutes it exits with `70`.


### status

Shows whether the game that was started with `flame run` is running, and whether it can be
reached:

```shell
$ flame status
Running: yes
Name: macos
Device: macOS
Project: /path/to/my_game
Control port: 50312
Process id of flutter run: 12345
Dart VM Service URI: ws://127.0.0.1:50300/abc123=/ws
Reachable: yes
Paused: no
```

The command exits with `0` only when the game is running and the Flame game in it can be reached
through the Dart VM Service, or the app shows its widgets but has no game yet, and with `69`
otherwise. That includes the time while the game is
still starting, so a script that starts the game in the background can wait for it:

```shell
flame run -d macos < /dev/null > run.log 2>&1 &
until flame status > /dev/null; do sleep 1; done
```

When several instances of the project are running, they are all listed after the status of the
current one, see [running several instances of one
game](#running-several-instances-of-one-game).

These are the options:

- `--json`: Prints the status as JSON instead of text, with the fields `running`, `name`,
  `device`, `projectDirectory`, `controlPort`, `processId`, `vmServiceUri`, `reachable` and
  `paused`, and an `error` that says why the game is not running or not reachable. Fields that are
  not known are left out. The `instances` field lists all the running instances of the project with
  the same fields, and whether each one is the `current` one.
- `--instance`: Shows only the instance with this name.
- `--port` (`-p`): Shows only the `flame run` with this control port.
- `--uri` (`-u`): Checks a game that was not started with `flame run` instead, by its Dart VM
  Service URI. Only the URI, whether the game is reachable and whether it is paused are reported
  then.


### logs

Prints the output of the `flutter run` that `flame run` started, which includes everything the
game prints and the exceptions it throws:

```shell
flame logs --lines 50
```

`--lines` (`-n`) is the number of lines from the end to print, 100 by default, and `--follow`
(`-f`) keeps printing new output until the game is stopped. The log is kept after the game has
stopped, so it can still be read after a crash. With `--instance` the log of a specific instance is
printed, which is kept until the next instance with the same name is started.


### devtools

Opens the Flutter DevTools for the running game in the browser, where the Flame tab holds the
[Flame DevTools extension](debug.md#devtools-extension):

```shell
flame devtools
```

The command checks that the game is reachable and then runs `dart devtools` with the URI of the
game, so it needs the Dart SDK on the `PATH` like the other commands need Flutter, and it keeps
serving the DevTools until it is stopped with `Ctrl+C`. The game is found the same way as by the
other commands, so `--uri` (`-u`) reaches a game that was not started with `flame run`. With
`--no-launch-browser` only the URL of the DevTools is printed, to open it in a browser of your
choice or to hand it to someone else.

The DevTools only show the tab of an extension that is enabled in the `devtools_options.yaml` of
the project, and ask whether to enable it otherwise. The command enables the Flame extension in
that file before it starts the DevTools, creating the file if the project has none and keeping the
other settings in it, so the Flame tab is there right away. The DevTools open on their overview
page, select the Flame tab to get to the extension.


### games

Lists the games of the app with their id, type and size, whether they are attached to a
`GameWidget`, and which one is the current game that the commands go to, see [several games in one
app](#several-games-in-one-app):

```shell
$ flame games
MyGame (id: 6126309) size 800,600, attached
PlanetGame (id: 501827364) size 120,120, attached, current
```

A game that is not attached is only listed while it is the current one, which is the case when no
other game is attached. The id of a game changes when the app is restarted. The list is empty as
long as the app has not created a game.


### snapshot

Renders the whole game to a PNG image:

```shell
flame snapshot --output snapshot.png
```

The game is rendered through the camera and with the game's background color, the same way that it
is currently shown on the screen. Flutter overlays are not part of the game canvas, so they are only
included with `--app`. The command prints the absolute path of the written image.

These are the options:

- `--uri` (`-u`): The Dart VM Service URI of the running game, not needed when the game was
  started with `flame run`.
- `--output` (`-o`): The file that the PNG image is written to, by default `flame_snapshot.png`.
- `--pixel-ratio` (`-p`): Renders the image in a higher resolution, for example `2` renders an
  800x600 game to a 1600x1200 image.
- `--component` (`-c`): The id of a single component to render instead of the whole game, see the
  [tree](#tree) command for how to find the id.
- `--app`: Renders the whole app instead of only the game, see [snapshots of the whole
  app](#snapshots-of-the-whole-app).
- `--world` (`-w`): Renders the whole world directly instead of through the camera, so that
  components that are off screen are visible too. The image covers the bounding rectangle of all
  the position components in the world.
- `--rect` (`-r`): Renders only this part of the world, given as `x,y,width,height` in world
  coordinates, for example `--rect -100,-100,200,200`.
- `--max-size` (`-m`): The maximum length in pixels of the longest side of the image, for example
  `--max-size 1024` to keep the image within the limits of an AI model. The image is rendered with
  a lower pixel ratio when it would be larger, so the aspect ratio is kept and nothing is cropped.
- `--annotate` (`-a`): Draws the outline of every visible position component on the image,
  labeled with its id and type, see [annotated snapshots](#annotated-snapshots).
- `--filter` (`-f`): A regular expression, matched case insensitively against the type of the
  components like for [tree](#tree), so that only the matching components are annotated. It needs
  `--annotate`.

A single component is rendered together with its children, but without the camera. For a
`PositionComponent`, the image covers the component's bounding rectangle, with its anchor, angle
and scale taken into account. For the `World` it covers all the position components in it, like
`--world`. Other components are rendered in a 100x100 image.

```shell
flame snapshot --component 220731871
```

The pixel coordinates of a snapshot of the whole game, at the default pixel ratio, are the same
coordinates that the [input](#input) commands take, so a position found in the image can be
tapped directly.

When `--max-size` lowers the pixel ratio, the command prints the size of the image and the pixel
ratio that it was rendered with before the path. Divide a pixel coordinate by that pixel ratio to
get the canvas coordinate.


#### Snapshots of the whole app

With `--app` the image shows everything that the app does: the game, the widgets around it, its
overlays, and dialogs and bottom sheets on top of it. This also works when no game is on the
screen:

```shell
flame snapshot --app --output app.png
```

The pixels of the image, divided by the pixel ratio, are positions in the app, which
[widget tap](#widget) takes and [widgets](#widgets) reports. They are not the canvas coordinates of
the [input](#input) commands, unless the game fills the whole app.

Only `--output`, `--pixel-ratio` and `--max-size` can be combined with `--app`. Platform views, such
as a web view or a map, are drawn by the operating system and are missing in the image.


#### Annotated snapshots

With `--annotate` the outline of every visible `PositionComponent` is drawn on top of the image,
together with a label that holds the id of the component and its type. The outlines follow the
component through the camera, so they are rotated and scaled with the viewfinder and the viewport,
and they line up with the image in all the modes above, at any pixel ratio. This lets an AI model
match what it sees in the image with the output of [tree](#tree), and then use the ids with
[inspect](#inspect), [set](#set) or `snapshot --component`.

The annotated components are also printed, one per line before the path of the image, with their
bounding box in the pixel coordinates of the image as `x,y,width,height`:

```shell
$ flame snapshot --annotate --filter 'player|enemy'
Player (id: 220731871) box 368,268,64,64
Enemy (id: 220731872) box 568,268,64,64
/path/to/flame_snapshot.png
```

Components that are hidden with `HasVisibility`, that have no size, or that are outside of the
image or the viewport are left out, and the labels are moved apart when they would cover each
other. In a busy game, use `--filter` to only annotate the components you are interested in.


### tree

Prints the component tree of the game, together with the id and the attributes of every
component:

```shell
$ flame tree
MyGame (id: 6126309)
  World (id: 729356887) priority -2147483647
    Player (id: 220731871) position 100,200, size 32,32, anchor center
    Enemy (id: 220731872) position 300,200, size 32,32, angle 1.57, anchor center
  CameraComponent (id: 167418721)
    Viewfinder (id: 429571719)
    MaxViewport (id: 703047016) size 800,600
```

Attributes with their default value, such as an angle of `0` or the `topLeft` anchor, are left
out. The id of a component is its `hashCode`, so it stays the same for as long as the component
exists, but it changes when the game is restarted.

These are the options, in addition to `--uri`:

- `--filter` (`-f`): A regular expression, matched case insensitively against the type of the
  components. Only the matching components are shown, together with their ancestors and their
  children. For example `flame tree --filter enemy` shows all the enemies and where they are in
  the tree.
- `--depth` (`-d`): The number of levels below the game to show, for example `1` shows only the
  direct children of the game.
- `--json`: Prints the tree as JSON instead of text. Every node has an `id`, a `name`, the
  `toString` of the component, its `attributes` and its `children`.


### inspect

Prints the details of a single component:

```shell
$ flame inspect 220731871
type: Player
id: 220731871
parent: 729356887
children: 2
debugMode: false
priority: 0
position: 100.0, 200.0
size: 32.0, 32.0
angle: 0.0
scale: 1.0, 1.0
anchor: center
toString: Player()
```

The position, size, angle, scale and anchor are only shown for a `PositionComponent`. Pass
`--json` to get the same information as JSON.


#### Properties of the game

State that only your game knows about, like health, a score or a velocity, is shown too when the
game registers a [component inspector](debug.md#component-inspectors) for the component. The same
properties are then also shown in the DevTools. They come after the other details, grouped by the
title of their section:

```shell
$ flame inspect 220731871
type: Player
...
Player:
  health: 3
  velocity: 120.0, 0.0
  nickname: "Ember"
  state: running
  tint: null
  score: 1200 (read-only)
  level: error: Bad state: Not loaded (read-only)
Inventory: error: Bad state: No element
```

The properties have the names that they are registered with, and not the labels from the DevTools. A
property without a setter is read-only. Texts are in quotes, so that they can be told apart from
`null`. If the getter of a property throws, its error is shown instead of the value, and if the
whole inspector throws, the error is shown for the section.

The sections that are built into Flame are marked with `(built-in)`, which are `Text` for a
`TextComponent`, and `Rendering` for a component with `HasVisibility` or `HasPaint`. They can be
changed and waited for like the ones of the game. The built-in sections that only repeat the details
above, like `Position`, are left out.


### set

Changes the attributes of a component and prints its details afterwards:

```shell
flame set 220731871 --position 150,200 --angle 0.5
```

These are the attributes that can be changed:

- `--position`: The position, as `x,y`.
- `--size`: The size, as `width,height`.
- `--angle`: The angle in radians.
- `--scale`: The scale, as `x,y` or as a single number that is used for both.
- `--anchor`: The anchor, as a name like `center` or `bottomRight`, or as `x,y` between 0 and 1.
- `--priority`: The render priority.

The priority can be changed on any component, the other attributes only on a `PositionComponent`.

The [properties of the game](#properties-of-the-game) are changed with these options, which can be
given several times and combined with the ones above:

- `--property` (`-p`): A property and its new value, as `name=value`.
- `--property-null`: The name of a property to set to null, if it can be null.

```shell
flame set 220731871 --property health=5 --property velocity=100,0
flame set 220731871 --property state=jumping --property "nickname=Ember the Great"
flame set 220731871 --property-null tint
```

The value of a vector is `x,y`, where a coordinate that is left out keeps its value, as in `10,`. An
enum takes the name of a value, an anchor `center` or `Anchor(0.2, 0.3)`, and a color `#AARRGGBB`.
Everything after the `=` is the value, including any spaces.

If several sections have a property with the same name, the command fails with `65` and lists what
can be used instead: the title of the section and the name, like `Player/health`, or
`built-in/Position/position` and `registered/Position/position` if one of the game's sections has
the same title as one that is built into Flame. If any of the properties doesn't exist or is
read-only, nothing is changed. The game checks the values one by one though, so the changes before
an invalid value are kept.


### camera

Shows the position and the zoom of the camera, and which part of the world is visible through it:

```shell
$ flame camera
camera: CameraComponent
id: 167418721
position: 0,0
zoom: 1.0
angle: 0.0
visible world: -400,-300 size 800,600
following: no
```

With options it changes the camera first, for example to look at a part of the world that is not
visible:

```shell
flame camera --position 1000,200 --zoom 0.5
flame camera --component player
```

These are the options:

- `--position`: Moves the camera to this position in the world, as `x,y`.
- `--component` (`-c`): Moves the camera to a component, given by its id or by the name of its
  `ComponentKey`. `--anchor` (`-a`) selects a point of it, the center by default.
- `--zoom` (`-z`): The zoom level, where `2` shows everything twice as large as `1`.
- `--camera`: The id or the name of the `ComponentKey` of the camera, for a game with several. By
  default it is the `camera` of the game, or the one that shows the world of the component.

The camera moves right away. If it was following a component it stops doing that, since it would
otherwise move back in the next frame, and the output says so. The bounds that were set with
`setBounds` still apply, so the printed position can differ from the one that was asked for.


### pause, resume and step

The game loop can be paused and resumed, and a paused game can be advanced frame by frame:

```shell
flame pause
flame step --frames 60
flame snapshot
flame resume
```

`step` takes `--frames` (`-n`) for the number of frames to advance, and `--time` (`-t`) for the
time in seconds that passes in each frame, which is a sixtieth of a second by default. It pauses
the game first if it is running.

Pausing the game before taking a snapshot makes the snapshot stable, and stepping a fixed number of
frames between snapshots makes the comparison repeatable.


### debug

Shows or changes the debug mode, which renders hitboxes, bounds and other debug information on top
of the components:

```shell
flame debug on
flame snapshot
flame debug off
```

Without `on` or `off` it prints the current state. Pass `--component <id>` to change the debug
mode of a single component instead of the whole game.


### overlays and overlay

`overlays` lists the registered overlays of the game and which of them are shown:

```shell
$ flame overlays
PauseMenu (shown)
Settings
```

`overlay show <name>` and `overlay hide <name>` show or hide a single overlay without affecting
the others, and `overlay only <name>` shows one overlay and hides all the others. Overlays are
Flutter widgets, so they are only part of the images that `snapshot --app` takes, and their buttons
are tapped with [widget tap](#widget).


### widgets

Lists the Flutter widgets that the app shows around and on top of the game, such as its menus,
forms, dialogs and overlays, whether a game is on the screen or not:

```shell
$ flame widgets
Text "Welcome back" (id: 932481462) position 16,72, size 768,20
TextFormField "Email" (id: 480533190) value "", position 16,92, size 768,48
FilledButton "Log in" (id: 16620907) key login, position 16,160, size 768,48
TextButton "Register" (id: 432354611) position 16,208, size 768,48, disabled
```

The list has the texts, the buttons and the text fields, in the order of the widget tree. A button
is every widget that reacts to taps, also the ones that you built yourself with a
`GestureDetector`, and is listed together with its text, or with its tooltip or semantic label if
it only has an icon. A text field is listed with its label, hint or placeholder and with its
content, where the characters of a password are replaced by dots. The position is the top left
corner in logical pixels from the top left corner of the app. A button or field that is `covered`
can't be tapped, for example because a dialog is in front of it.

The id of a widget stays the same for as long as it is in the widget tree.

These options narrow the list down, and are the same for [widget tap](#widget) and
[wait widget](#wait). When several are given, all of them have to match:

- `--text`: A text or label, without regard to case. If no widget has exactly this text, the ones
  that contain it are used, unless `--exact` is given.
- `--key`: The value of the `ValueKey` of the widget, for example `login` for a widget with the key
  `ValueKey('login')`.
- `--type`: The type of the widget, for example `FilledButton`. The type arguments can be left out.
- `--id`: The id from an earlier list.

With `--key`, `--type` or `--id` every widget in the tree is searched, not only the texts, buttons
and fields, and `--text` can then be anywhere within the widget. So this finds the card of a level:

```shell
flame widgets --type Card --text "Level 2"
```

Widgets that are not visible, because they are scrolled out of view, transparent or on a page that
is behind another one, are left out. `--off-screen` adds the ones that are scrolled out of view or
transparent. A lazy list, such as a `ListView.builder`, only has the children close to its visible
part in the tree, so the rest of them can't be listed.


### widget

Uses the widgets of the app, to get through a menu, a form or a dialog. `widget tap` taps a widget,
and `widget enter` replaces the content of a text field:

```shell
flame widget enter "dash@example.com" --label Email
flame widget enter "secret" --key password --submit
flame widget tap --text "Log in"
flame wait component Player
```

`widget tap` chooses the widget with the options of [widgets](#widgets). It is tapped in the center
of its visible part and with the same events as a real tap. If several widgets match, the one that
isn't covered by something else is tapped. If that still leaves more than one, the command fails
and lists them. Choose one of them with its `--id`, or with `--index`, which counts the matching
widgets from 0 in the order that `widgets` lists them. If no widget matches, the scrollable areas on
the screen are scrolled until one does, so the children of a lazy list are found too.

The command fails with `65` instead of tapping when the widget is not visible, is disabled or is
covered by something else.

Pass a position instead to tap there, in the coordinates of a [snapshot of the whole
app](#snapshots-of-the-whole-app):

```shell
flame widget tap 400,300
```

The tap goes to whatever is there, which can also be the game or the barrier around a dialog.

`widget enter` chooses the text field with `--label`, which is its label, hint or placeholder and
is matched like `--text`, with `--key`, `--id` or `--index`, where `--index 0` is the first field
on the screen. Without any of them the text goes to the field that has the focus. The field is
focused, and its input formatters and `onChanged` are called like when the text is typed.
`--submit` (`-s`) presses the action button of the keyboard afterwards, which calls `onSubmitted`.


### eval

Evaluates a Dart expression in the running app and prints the result:

```shell
$ flame eval 'game.world.children.length'
12
$ flame eval 'game.camera.viewfinder.zoom'
1.0
```

`game` is the current game, or the one that `--game` selects. Apart from that the expression can use
the names that are visible in the library with the `main` function. Pass the URI of another one with
`--library` (`-l`) to use its names, including the private ones:

```shell
flame eval 'Settings.instance.volume = 0.5' --library package:my_game/settings.dart
```

An object is printed with its `toString`. The expression can also change the state of the app. It is
evaluated synchronously, so it can't use `await`, and a `Future` is printed as it is instead of its
result. An expression that doesn't compile fails with `65`, and one that throws with `70`.

Evaluating expressions needs the compiler of the tool that started the app, so `flame run`,
`flutter run` or the IDE has to still be running. It works on the web too, with these differences:

- All numbers are doubles in JavaScript, so `4.0` is reported as the integer `4`.
- An error that the expression throws is printed as its result, for example
  `Error: Bad state: No element`, and the command exits with `0`.


### input

Sends taps, drags, pinches, scrolling and key presses to the game, so that it can be played from
the terminal:

```shell
flame input tap 400,300
flame input drag 100,300 500,300 --duration 0.5
flame input pinch 400,300 --scale 2
flame input scroll 400,300 --by 0,100
flame input key space
flame input key arrowLeft --down
flame input key arrowLeft --up
```

Positions are in canvas coordinates, the same ones as the pixels of a `snapshot` of the whole
game at pixel ratio 1. The events go through the same dispatchers as real input, so they reach the
components with the `TapCallbacks`, `DragCallbacks`, `ScaleCallbacks` and `ScrollCallbacks` mixins,
in the same order and with the same propagation rules. If the game has no component that handles the
event, the command fails with exit code `65` and says which mixin is missing.


#### Drags and pinches

A drag sends a start event, `--steps` (`-s`) update events evenly spaced between the two positions,
and an end event. By default there are 10 updates, which are all sent at once, so the game doesn't
advance during the drag and it ends without a velocity.

With `--duration` (`-d`) the drag takes that number of seconds, like one with a finger. The updates
are then spread over that time, 60 per second unless `--steps` is given, and the drag ends with the
velocity that it had, so that games that throw or fling things react to it. The command returns when
the drag is done:

```shell
flame input drag 100,300 500,300 --duration 0.3
```

A pinch moves two fingers around a position or a component, and takes `--duration` and `--steps`
too. At least one of these options is needed:

- `--scale`: How much the distance between the fingers changes, where more than `1` moves them
  apart.
- `--rotation` (`-r`): How much the fingers rotate, in radians.
- `--move`: How much the point between the fingers moves, as `x,y` on the canvas.

```shell
flame input pinch 400,300 --scale 0.5 --rotation 1.57 --duration 0.5
flame input pinch --component map --scale 2
```


#### Scrolling

A scroll needs `--by` (`-b`), which is how far to scroll in logical pixels as `x,y`. Positive
numbers scroll to the right and down, and one step of a mouse wheel is often around 100:

```shell
flame input scroll 400,300 --by 0,-100
```


#### Positions in the world

With `--world` (`-w`), the positions of a tap, drag, pinch or scroll are in the coordinates of the
world instead of the canvas, the same ones that `tree` prints for the components that are added
directly to the world:

```shell
$ flame input tap 1000,-200 --world
Tapped world position 1000,-200 at 412.5,300.
$ flame input drag 0,0 100,50 --world
```

The game converts them through its camera, or through another one that is given with `--camera` as
an id or the name of its `ComponentKey`. A position that is not visible through the camera can't be
touched, so the command then fails with exit code `65`. Move the camera there first with
[camera](#camera).


#### Components

Instead of a position, a tap, pinch, scroll or either end of a drag can target a component, which is
easier than finding its pixels in a snapshot:

```shell
$ flame input tap --component 220731871
Tapped component 220731871 at 412.5,300.
$ flame input tap --component 220731871 --anchor topLeft
$ flame input drag --from-component 220731871 600,300
$ flame input drag 100,300 --to-component 81726354
$ flame input drag --from-component 220731871 \
    --to-component 81726354 --to-anchor 0.5,0
```

A component is given by its id, as `tree` prints it, or by the name of its `ComponentKey`, for
example `--component player` for a component created with `key: ComponentKey.named('player')`. A
value that is a number is always used as an id. The component has to be a `PositionComponent`, and
by default its center is targeted. `--anchor` for a tap, pinch or scroll, and `--from-anchor` and
`--to-anchor` for a drag, target another point of the component, either as an anchor name like
`topLeft` or `bottomCenter`, or as `x,y` between `0` and `1`, where `0,0` is the top left corner.

The game converts the point to canvas coordinates through all the transforms that the component is
rendered with, including the viewfinder and viewport of the camera when the component is in a
world, and the command prints where the event was sent. When several cameras show the world, the
`camera` of the game is used if it is one of them. If the component is not visible on the canvas,
for example because it is outside of the view of the camera, the command fails with exit code `65`
instead of sending the event.


#### Widgets on top of the game

The events are sent straight to the game, so they also reach it when a Flutter widget such as a
dialog, another page or an overlay is on top of it. A real touch would go to that widget instead,
which the command warns about:

```shell
$ flame input tap 400,300
Tapped at 400,300.
Warning: a real touch would have gone to ModalBarrier instead of the game. Pass
--hit-test to not send the input in that case.
```

With `--json` the name of the widget is in the `blockedBy` field, which is left out when nothing is
in the way. Pass `--hit-test` to make the command fail with exit code `65`, without sending
anything, when another widget would have received the touch. Only the position where the input
starts is checked.


#### Keys

Keys are delivered to the `onKeyEvent` of a game with the `HasKeyboardHandlerComponents` or
`KeyboardEvents` mixin. A key is named like the `LogicalKeyboardKey` constants, for example
`space`, `enter`, `escape`, `arrowLeft`, `a` or `digit1`, and the name is matched without regard
to case, spaces and underscores. By default the key is pressed and released right away. Pass
`--down` to hold it, for example to keep a character walking while stepping the game, and `--up`
to release it again.


### wait

Blocks until a condition holds in the game, or until a timeout is reached, so that a script or an
agent doesn't have to sleep and guess how long something takes. For example, tap a button and wait
until the game over overlay is shown:

```shell
flame input tap 400,300
flame wait overlay GameOver
```

The command checks the condition right away and then again at a fixed interval, all over one
connection to the game. When the condition holds it prints what matched and exits with `0`. When
the timeout is reached first it says what it found instead and exits with `75`, which is also the
case when the game doesn't answer in time, for example because it is stopped at a breakpoint. If
the game stops while waiting it exits with `69` like the other commands.

These are the conditions:

- `wait component <type pattern>`: Waits until a component exists whose type matches the regular
  expression, matched case insensitively like `tree --filter`, and prints the matching components
  with their ids and attributes. `Enemy` also matches `EnemyBullet`, use `^Enemy$` to match only
  the type `Enemy`.
- `wait widget`: Waits until a visible widget exists that matches `--text`, `--key`, `--type` or
  `--id`, which work like for [widgets](#widgets), and prints the matching widgets.
- `wait overlay <name>`: Waits until the overlay is shown, or with `--hidden` until it is hidden.
  An overlay that isn't registered fails right away with `65`.
- `wait paused` and `wait resumed`: Wait until the game loop is paused or running.

If the app hasn't created a game yet, the conditions about a game wait for that too, so they can be
used right after tapping the button that starts it.

The `component` condition takes these options to narrow it down:

- `--id`: Only matches the component with this id. The type pattern can be left out then.
- `--where` (`-w`): Only matches the components with a numeric attribute that compares to a value,
  for example `--where "position.x > 100"`. The attributes are `position.x`, `position.y`,
  `size.x`, `size.y`, `scale.x`, `scale.y`, `angle` and `priority`, and the operators are `<`,
  `<=`, `>`, `>=`, `==` and `!=`. Quote the condition, since the shell would otherwise treat `>`
  and `<` as redirecting input and output. It can be given several times, and all of them have to
  hold. The [properties of the game](#properties-of-the-game) can be compared too, see
  [below](#conditions-on-properties-of-the-game).

These work for both `component` and `widget`:

- `--count` (`-n`): Waits until exactly this number of components match.
- `--at-least`: Waits until at least this number of components match.
- `--gone`: Waits until no components match, for example until a component has been removed.

```shell
flame wait component Enemy --at-least 3
flame wait component --id 220731871 --gone
flame wait component Player --where "position.x >= 500" --timeout 30
flame wait widget --text "Loading" --gone
```

These options are shared by all the conditions, in addition to `--uri`:

- `--timeout` (`-t`): The number of seconds to wait, 10 by default. With `0` the condition is
  checked once, which works as an assertion in a script.
- `--interval` (`-i`): The number of seconds between two checks, `0.2` by default.
- `--json`: Prints what matched as JSON instead of text. For `component` that is the list of
  matching components, with the same fields as in `tree --json` but without the children, for
  `widget` the same as `widgets --json`, for `overlay` the same as `overlays --json`, and for
  `paused` and `resumed` whether the game is paused.

A paused game doesn't change, so a condition that depends on the game loop only holds once the game
is resumed or stepped.


#### Conditions on properties of the game

With `--where` the [properties of the game](#properties-of-the-game) are compared by their name, or
by the title of their section and their name when the name isn't unique, like for [set](#set):

```shell
flame wait component Player --where "health <= 0"
flame wait component Player --where "Player/velocity.x > 0" --where "state == running"
flame wait component Player --where "tint != null" --timeout 0
```

- Numbers are compared with all the operators, and the coordinates of a vector with `.x` and `.y`
  after its name.
- All the other types only with `==` and `!=`: a boolean with `true` or `false`, an enum with the
  name of a value, an anchor with `center` or `Anchor(0.2, 0.3)`, a color with `#AARRGGBB` and a
  text as it is. Put a text in quotes to compare it with an empty one or with the text `null`, for
  example `nickname == ""`.
- Any property can be compared with `null`. A property that is null is not equal to any other value,
  and it is neither lower nor higher than a number.
- `position`, `size`, `scale`, `angle` and `priority` are always the attributes of the component. If
  the game has a property with one of these names, put its section in front.

A comparison that makes no sense, like `state == sleeping` for an enum without that value, fails
right away with `65`. A component without the property doesn't match. When none of the components
has it, or when it can't be read because its getter throws, `--gone` and `--count` don't hold either
and the message on a timeout says why, so a misspelled name isn't mistaken for a component that is
gone.

The properties aren't part of the component tree, so every check asks the game for the properties of
each component that matches the type, the `--id` and the attributes. Use a type pattern that only
matches a few components, or a longer `--interval`, if the game has thousands of them.


### diff

Compares two PNG images, for example two snapshots, and reports how much and where they differ:

```shell
$ flame diff before.png after.png --output diff.png
4.17% of the pixels differ (20000 of 480000), within the rectangle
300,250 of size 200x100.
/path/to/diff.png
```

The bounding rectangle of the changes makes it easy to tell what moved, even when the difference
is too small to notice by looking at the two images. With `--output` the differing pixels are
written in red on top of a dimmed version of the second image. `--threshold` (`-t`) is how much
a color channel may differ, from 0 to 255, before a pixel counts as different, which helps with
anti-aliasing. `--exit-code` makes the command exit with `1` when the images differ, like
`git diff`, for use in scripts.


### mcp

Runs an [MCP](https://modelcontextprotocol.io) server on the standard input and output, which
offers the other commands as tools to AI coding agents, so that they don't have to go through a
terminal. See [using the CLI as an MCP server](#using-the-cli-as-an-mcp-server).


## Using the CLI from scripts and agents

Every command that prints a result, which is all except `run` and `mcp`, takes `--json`. The result
is then printed as a single JSON value on the standard output instead of as text, so that scripts
and AI coding agents never have to parse prose:

```shell
$ flame snapshot --output snapshot.png --json
{
  "path": "/path/to/my_game/snapshot.png",
  "width": 800,
  "height": 600,
  "pixelRatio": 1.0,
  "bytes": 48213
}
```

When a command that was called with `--json` fails, the error is printed as JSON on the standard
output too, in place of the result, and the command exits with the same exit code as without
`--json`:

```shell
$ flame step --frames 0 --json
{
  "error": {
    "message": "--frames has to be a positive integer.",
    "exitCode": 64,
    "kind": "usage"
  }
}
```

That way the standard output of a command with `--json` always holds exactly one JSON value, and
a script can check the exit code first and then read either the result or the `error` object. The
`kind` is the name of the exit code, see [exit codes](#exit-codes), for example `unavailable` when
no running game was found. Output that is not part of the result, such as the output of
`flutter create` in `flame create`, goes to the standard error.

These are the results of the commands:

- `create`: The `name` of the game, the absolute `path` of its directory, the `template` it was
  created from and the directories of the installed `skills`, relative to the `path`. The list is
  empty with `--no-skills`, or when they could not be installed.
- `reload` and `restart`: Whether the reload succeeded as `ok`, the `message` that `flutter run`
  reported and all the `output` lines that it printed meanwhile. A failed reload is reported in the
  result too, with `ok` set to `false` and the exit code `70`, since the compile errors in the
  `output` are what is needed to fix the code.
- `stop`: The same `ok`, `message` and `output` as `reload`, where `ok` is `false` when
  `flutter run` did not exit in time.
- `status`: The fields that are described in [status](#status), including the `instances`. A game
  that is not running or not reachable is reported in the result too, with the exit code `69`.
- `logs`: The `path` of the log and the last `lines` of it. `--follow` cannot be combined with
  `--json`.
- `devtools`: Starts `dart devtools` with `--machine`, so that its output is one JSON object per
  line, such as the `server.started` event with the host and port of the DevTools. This is the only
  command that prints more than one JSON value.
- `games`: The `games`, each with its `id`, `type`, `size` as `[width, height]` or `null` when it
  was not laid out yet, and whether it is `attached` and the `current` one.
- `snapshot`: The absolute `path` of the image, its `width` and `height` in pixels, the
  `pixelRatio` it was rendered with, which is lower than `--pixel-ratio` when `--max-size` scaled
  it down, and the size of the file in `bytes`. The `width` and `height` are `null` when the image
  that the game returned is not a valid PNG. With `--annotate` it also has the `annotations`, each
  with the `id` and `name` of the component and its `box` as `[x, y, width, height]` in the pixels
  of the image.
- `tree`: The root of the component tree, or `null` when no component matches `--filter`. Every
  node has an `id`, a `name`, the `toString` of the component, its `attributes` and its
  `children`.
- `inspect` and `set`: The details of the component, the same fields as in the text output. The
  [properties of the game](#properties-of-the-game) are in `sections`, each with a `title` and its
  `properties`, or an `error`, in the format that is described in
  [Inspector JSON](debug.md#inspector-json). The `sections` are left out if the game uses a version
  of Flame without them.
- `camera`: The `id` and `name` of the camera, its `position`, `zoom` and `angle`, the
  `visibleWorldRect` as `[x, y, width, height]`, whether it is `following` a component, and whether
  it was `stoppedFollowing` by the command.
- `pause`, `resume` and `step`: Whether the game is `paused` afterwards. `step` also has the number
  of `frames`, the `frameTime` and `totalTime` in seconds, and whether the game `wasPaused`
  before.
- `debug`: Whether the `debugMode` is on, and the `component` it applies to, or `null` for the
  whole game.
- `overlays`: The names of all the registered `overlays`, and the `active` ones.
- `overlay show`, `hide` and `only`: The `overlay` and whether it is `shown`, and for `only` also
  `othersHidden`.
- `input tap`, `drag`, `pinch`, `scroll` and `key`: The kind of `input` and what was sent: the
  `position` of a tap, pinch or scroll, the `from` and `to` positions of a drag, the `scale`,
  `rotation` and `move` of a pinch, the `delta` of a scroll, the `steps` and, if one was given, the
  `duration` of a drag or pinch, and the `key` and `action` of a key press. The positions are in
  canvas coordinates, also when a component or a position in the world was targeted. A component is
  then given as `component`, or as `fromComponent` and `toComponent` for a drag, either as the
  number of its id or as the name of its `ComponentKey`, and a position in the world as
  `worldPosition`, or as `fromWorldPosition` and `toWorldPosition`. `blockedBy` is the widget that
  a real touch would have gone to, and is left out when that is the game.
- `widgets`: The `widgets`, each with its `id`, its `kind`, which is `text`, `button`, `field` or
  `widget` for the others, its `type`, `position`, `size`, and whether it is `visible` and
  `hittable`, which means that a tap reaches it. The `key`, `text` and `label` are left out when the
  widget has none. Buttons and fields also have `enabled`, checkboxes and switches `checked`, the
  chosen tab `selected`, and fields their `value` and whether they are `focused`.
- `widget tap` and `widget enter`: The `widget`, for a tap as it was before it, and the `position`
  of the tap.
- `eval`: The `type` of the result and its `value`, which is a string for everything other than
  numbers, booleans and `null`.
- `diff`: Whether the images are `identical`, the number of `differingPixels` and `totalPixels`,
  the `percentage` that differs, the `bounds` of the differences with `left`, `top`, `width` and
  `height` or `null` when the images are identical, and the absolute path of the `output` image or
  `null`.

`flame run` passes its arguments on to `flutter run`, so it has no `--json`. Don't pass
`--machine` on to `flutter run` though: `flame run` controls `flutter run` through its terminal
input, which `--machine` replaces with JSON requests, so the `reload`, `restart` and `stop`
commands would stop working. Use the `--json` output of the other commands instead.


## Using the CLI as an MCP server

`flame mcp` is a server for the [Model Context Protocol](https://modelcontextprotocol.io), with
which AI coding agents can run, see and play the game through tools instead of shell commands.
Agents usually start it on their own, from a configuration like this one, for example in the
`.mcp.json` of the project:

```json
{
  "mcpServers": {
    "flame": {
      "command": "flame",
      "args": ["mcp"]
    }
  }
}
```

The server belongs to the project in the directory that it is started in. Pass another one with
`--directory` (`-d`) when the agent starts its servers somewhere else:
`"args": ["mcp", "--directory", "/path/to/my_game"]`.

The tools are named after the commands and take the same arguments and options, with the names of
the options in camel case, so `--max-size` becomes `maxSize`:

- `run`, `status`, `logs`, `reload`, `restart` and `stop`
- `games`, `snapshot`, `tree`, `inspect`, `widgets`, `eval` and `diff`
- `wait_component`, `wait_widget`, `wait_overlay`, and `wait_state` for `wait paused` and `wait
  resumed`
- `set`, `camera`, `pause`, `resume`, `step`, `debug`, `overlays`, and `overlay` with `show`, `hide`
  or `only` as its `action`
- `input_tap`, `input_drag`, `input_pinch`, `input_scroll` and `input_key`
- `widget_tap` and `widget_enter`

They return the same JSON as the commands with `--json`, and the same error when they fail, with
these differences:

- `snapshot` returns the image itself, and only writes it to a file when `output` is given. `diff`
  does the same with the image of the differences.
- `tree` and `widgets` return the text output, which is a lot shorter than the JSON.
- `run` takes the `arguments` for `flutter run` as a list and the name of the `instance`, and
  returns the [status](#status) of the game once it is reachable. When that takes longer than the
  `timeout`, 50 seconds by default, the game keeps starting in the background.

A game that was started with the `run` tool is stopped when the server stops, which is usually at
the end of the session. The tools work just as well with a game that you started yourself with
`flame run` in a terminal, which then keeps running.


## Exit codes

The commands follow the common Unix conventions for exit codes, so that scripts can tell failures
apart. The exit codes are stable, and with `--json` the name in parentheses is
the `kind` of the error:

- `0` (`success`): The command succeeded.
- `1`: Only from `diff --exit-code`, when the images differ, like `git diff`.
- `64` (`usage`): Incorrect use, for example an unexpected argument, an unknown or invalid option,
  or a missing argument.
- `65` (`data`): The game rejected the input, for example because there is no component or game with
  the given id or no component handles the input, or an input file could not be read or is invalid,
  such as a file that is not a PNG image or a `devtools_options.yaml` that is not valid YAML. It
  is also used when `flame create` would overwrite an existing project.
- `69` (`unavailable`): No running game was found, the game or `flame run` could not be reached,
  the game stopped while the command ran, the game runs a version of Flame that does not support
  the command, or `flutter` or `dart` could not be started.
- `70` (`software`): The game reported an error while running the command, a reload or restart
  failed, `flutter run` did not exit after `stop`, or a `flutter` command that `flame create` runs
  failed.
- `73` (`cantCreate`): The output file could not be written.
- `75` (`tempFail`): The condition of `wait` did not hold before the timeout.

`flame run` and `flame devtools` exit with the exit code of `flutter run` and `dart devtools`
once those have started.


## Compatibility

The commands use the [service extensions](debug.md#service-extensions) that Flame registers for its
DevTools extension. If the game runs an older version of Flame that does not have the service
extension that a command needs, the command says so and exits with `69`, update Flame in that case.
