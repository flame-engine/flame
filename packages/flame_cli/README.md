<!-- markdownlint-disable MD013 -->
<p align="center">
  <a href="https://flame-engine.org">
    <img alt="flame" width="200px" src="https://user-images.githubusercontent.com/6718144/101553774-3bc7b000-39ad-11eb-8a6a-de2daa31bd64.png">
  </a>
</p>

<p align="center">
A command line tool for inspecting and controlling running <a href="https://github.com/flame-engine/flame">Flame</a> games.
</p>

<p align="center">
  <a title="Pub" href="https://pub.dev/packages/flame_cli" ><img src="https://img.shields.io/pub/v/flame_cli.svg?style=popout" /></a>
  <a title="Test" href="https://github.com/flame-engine/flame/actions?query=workflow%3Acicd+branch%3Amain"><img src="https://github.com/flame-engine/flame/actions/workflows/cicd.yml/badge.svg?branch=main&event=push"/></a>
  <a title="Discord" href="https://discord.gg/pxrBmy4"><img src="https://img.shields.io/discord/509714518008528896.svg"/></a>
  <a title="Melos" href="https://github.com/invertase/melos"><img src="https://img.shields.io/badge/maintained%20with-melos-f700ff.svg"/></a>
</p>

---
<!-- markdownlint-enable MD013 -->

<!-- markdownlint-disable-next-line MD002 -->

# flame_cli

The `flame` command inspects and controls a Flame game that is running in debug mode, without
having to open the DevTools. This makes it possible for scripts and AI coding agents to, for
example, see what the game currently looks like.


## Installation

```shell
dart pub global activate flame_cli
```


## Usage

Create a new game, like `flutter create` but from a Flame template and with the Flame packages
set up:

```shell
flame create my_game
cd my_game
```

The game comes with an `AGENTS.md` and the Flame skills for AI coding agents, pass `--agents` to
choose which agents to install the skills for, or `--no-skills` to leave them out.

Start your game with `flame run` from your project directory. It takes the same arguments as
`flutter run`, and lets the other commands find the game:

```shell
flame run -d macos
```

Then render the whole game to a PNG image:

```shell
flame snapshot --output snapshot.png
```

List the components together with their ids, keys and attributes, and render a single component. A
component is given by its id, or by the name of its `ComponentKey`, which stays the same when the
game is restarted:

```shell
flame tree
flame snapshot --component 220731871
flame snapshot --component player
```

Annotate the snapshot with the box, id and type of every visible component, so that what is seen
in the image can be matched with the ids, and keep the image within the size limits of AI models:

```shell
flame snapshot --annotate --filter 'player|enemy' --max-size 1024
```

Hot reload or restart the game after changing the code, also merging changes to constructors and
`onLoad` methods into the live components while they keep their state, read its output, open the
Flutter DevTools with the Flame tab for the game, check whether it is running and stop it:

```shell
flame reload
flame reload --merge
flame logs
flame devtools
flame status
flame stop
```

Pause the game, step it forward a number of frames, inspect and change components, move and zoom
the camera, turn on the debug rendering and show or hide overlays:

```shell
flame pause
flame step --frames 60
flame inspect 220731871
flame set 220731871 --position 100,200
flame camera --component 220731871 --zoom 2
flame debug on
flame overlay show PauseMenu
```

A running game is tied to its project, so games from different projects never interfere. Several
instances of one project can run at once, for example on two devices. Each one has a name, the
device by default, `flame status` lists them, and the commands go to the one started last unless
another one is chosen with `--instance`:

```shell
flame run -d macos
flame run -d chrome --instance web
flame status
flame snapshot --instance macos
```

Builds for several platforms from one checkout can overwrite each other's files in
`build/flutter_assets`, so use a separate checkout for each platform or run one platform at a time.

The `--uri` option reaches a game that was started in another way, with the Dart VM Service URI
that `flutter run` prints.

If the app has several `FlameGame`s, the commands go to the one that was shown last. List them, and
select another one for a single command with its id or type:

```shell
flame games
flame snapshot --game MyGame
```

Play the game by sending taps, drags, pinches, scrolling and key presses, to a position on the
canvas or in the world or to a component from the tree, wait until something happens in the game,
and compare two snapshots:

```shell
flame input tap 400,300
flame input tap --component 220731871
flame input tap 1000,-200 --world
flame input drag --from-component 220731871 600,300 --duration 0.5
flame input pinch 400,300 --scale 2
flame input scroll 400,300 --by 0,100
flame input key space
flame wait overlay GameOver --timeout 5
flame wait component Enemy --gone
flame diff before.png after.png --output diff.png
```

Get through the menus, forms and dialogs around the game, which are Flutter widgets, also before a
game is shown. List them, fill them in and tap them, and take a snapshot of the whole app:

```shell
flame widgets
flame widget enter "dash@example.com" --label Email
flame widget tap --text "Log in"
flame wait widget --text "Welcome"
flame snapshot --app
```

Evaluate an expression in the running app:

```shell
flame eval 'game.world.children.length'
```

Pass `--json` to any command except `run` and `mcp` to get the result, or the error when it fails,
as JSON on the standard output, for use in scripts and by AI coding agents:

```shell
flame snapshot --json
```

AI coding agents can also use all of this through tools, with snapshots as inline images, when the
MCP server is added to their configuration:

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

Run `flame --help` for all the commands and options, and see the
[documentation](https://docs.flame-engine.org/main/flame/other/cli.html) for more information.
