# flame_navigation

`flame_navigation` finds paths through your game world. It moves characters along these paths and
keeps them away from obstacles.

You don't need to place waypoints or build a graph by hand. Instead, you **bake** the world. Baking
turns the obstacles into a grid of cells. Each cell knows if it can be walked on, and how much it
costs to walk on it. Agents then use this grid to find their way.

It takes three steps:

1. Add a `NavigationRegion` to the world. Tell it where the obstacles come from, for example the
   hitboxes of the world.
2. Add a `NavigationAgent` to each character that needs to move around.
3. Set the `target` of an agent.


## Getting started

```dart
class MyWorld extends World {
  @override
  Future<void> onLoad() async {
    add(
      NavigationRegion(
        bounds: const Rect.fromLTWH(0, 0, 800, 600),
        cellSize: 8,
        sources: [HitboxNavigationSource(this)],
      ),
    );

    add(Wall(position: Vector2(300, 0), size: Vector2(20, 400)));

    final agent = NavigationAgent(
      agentType: const NavigationAgentType(radius: 12),
      maxSpeed: 120,
      onTargetReached: () => print('Arrived!'),
    );
    add(
      CircleComponent(
        radius: 12,
        anchor: Anchor.center,
        position: Vector2(100, 300),
        children: [agent],
      ),
    );
    agent.target = Vector2(700, 300);
  }
}
```

Here, `Wall` is any component of your own that has a hitbox. For example, a `RectangleComponent`
with a `RectangleHitbox`.

The region bakes its grid in its first update, after the rest of the world is added. If a path is
needed before that, the region bakes its grid right away.

In this example, tap anywhere to send Ember there:

```{flutter-app}
:sources: ../../examples
:page: click_to_move_example
:subfolder: stories/bridge_libraries/flame_navigation
:show: widget code
:width: 480
:height: 320
```

You can find a complete example
[here](https://github.com/flame-engine/flame/tree/main/packages/flame_navigation/example). It has
agents of different sizes, mud, a sliding door and a panel to turn the debug views on and off.


## Regions and baking

A `NavigationRegion` splits its `bounds` into square cells. Each cell is `cellSize` wide.

- Small cells follow the shape of the obstacles more closely.
- Large cells make baking and finding paths faster.

A good cell size is about a third of the diameter of your smallest agent.

Add the region to the world, because its `bounds` and its paths are in world coordinates. A game
can have more than one region, for example one for each room. Each agent and obstacle uses the
region that it is in.

Baking has two parts:

1. Each cell gets the area that covers it. See [Areas](#areas).
2. The region measures how far each cell is from the closest obstacle. This distance is the
   **clearance** of the cell.

Thanks to the clearance, agents of all sizes can share one grid. An agent only walks on the cells
where it fits.

- A cell is **blocked** when an obstacle covers any part of it. An obstacle that lines up with the
  grid, like a tile of a tile map, blocks exactly the cells under it.
- The edges of the region count as blocked. This keeps the agents inside the region.
- The clearance is only measured up to `maxClearanceCells`, which is 32 cells by default. This
  limits the size of the agents. The largest radius that fits is `region.grid.maxAgentRadius`,
  which is `maxClearanceCells` cells. A smaller value makes `markDirty` faster.

In this example, three agents of different sizes share one grid. The colors show the
clearance. Tap anywhere to send all of them there:

```{flutter-app}
:sources: ../../examples
:page: agent_sizes_example
:subfolder: stories/bridge_libraries/flame_navigation
:show: widget code
:width: 480
:height: 320
```


When the world changes, you can update the grid in two ways:

- `region.bake()` bakes the whole grid again.
- `region.markDirty(rect)` bakes only one part of the world again, in the next update. This is much
  faster than baking the whole grid. When something moves, mark both its old and its new place.


### Sources

The obstacles and the areas come from the `sources` of the region. The region reads its sources
each time it bakes the whole grid, and after each call to `markDirty`. When only a
`NavigationObstacle` changed, it doesn't read them again.

- `HitboxNavigationSource(component)` bakes the hitboxes of all the descendants of `component`.
  - Use `filter` to choose which hitboxes to bake.
  - Use `area` to bake the hitboxes as an area instead of as obstacles.
  - It always skips the hitboxes of components that have a `NavigationAgent`, the hitboxes under a
    `NavigationObstacle`, the hitboxes of a `ScreenHitbox` and the hitboxes that are being removed.
- `ShapesNavigationSource([...])` bakes the `NavigationPolygon`s and `NavigationCircle`s that you
  give it. You can add more shapes to it later, and then bake again.

You can also write your own source. Implement `NavigationSource.collect` and return the shapes to
bake, in world coordinates.


### Obstacles that move

A `NavigationObstacle` is a component for things like doors and crates. The region bakes it while
it is mounted. When you add or remove it, the region bakes the part of the grid under it again.

- When `carve` is true, which is the default, the region also bakes it again each time it moves.
- When `carve` is false, it stays in the grid where you added it, even when it moves.

```dart
add(
  NavigationObstacle.rectangle(
    position: Vector2(400, 200),
    size: Vector2(20, 80),
    children: [DoorSprite()],
  ),
);
```

Here, `DoorSprite` is whatever component draws your door. The obstacle itself only draws in debug
mode.

Use `NavigationObstacle.polygon` and `NavigationObstacle.circle` for other shapes. Set the `area`
of an obstacle to bake it as an area instead, like a puddle that moves.

`HitboxNavigationSource` doesn't follow hitboxes that move. For those, call `markDirty` yourself,
or use a `NavigationObstacle`.

In this example, tap a door to open or close it, and drag the boxes around:

```{flutter-app}
:sources: ../../examples
:page: obstacles_example
:subfolder: stories/bridge_libraries/flame_navigation
:show: widget code
:width: 480
:height: 320
```


### Baking ahead of time

Baking a big world can take some time. You can avoid it while the game runs:

1. Bake the grid once, and save it with `grid.toBytes()`.
2. Add the bytes to the assets of your game.
3. Load the grid when the game starts, and give it to the region.

```dart
final bytes = await game.assets.readBinaryFile('navigation/level_1.bin');
final region = NavigationRegion(
  bounds: levelBounds,
  cellSize: 8,
  grid: NavigationGrid.fromBytes(bytes),
);
```

Bake the grid with the same `bounds`, `cellSize`, `maxClearanceCells` and `maxSnapDistance` as the
region. In debug mode, the region checks this.

The loaded grid keeps everything that it was baked with. The region bakes its `sources` and its
obstacles on top of it. So the region only needs the parts of the world that were not baked ahead
of time, like the obstacles that move.

`NavigationGrid.fromBytes` throws a `FormatException` when the bytes are not a grid saved by a
compatible version of this package.


## Agents

Add a `NavigationAgent` as a child of the component that it moves. When you set its `target`, the
agent finds a path and moves its parent along it at `maxSpeed`.

The parent can be anywhere in the component tree, even inside components that are moved or scaled.
This works because the agent uses world coordinates.

The agent picks its region in this order:

1. the `region` that you give it;
2. the closest `NavigationRegion` among its ancestors;
3. the region whose bounds contain the agent;
4. any region in the game.

When the agent leaves the bounds of its region, it picks a region again in the same order.

The agent has these settings and properties:

- `agentType` sets the size of the agent and the areas that it can walk on. A big agent never goes
  through a gap that is too small for it.
- `path` is the path that the agent follows. `nextWaypoint` is the point that it moves to next.
- `isFinished` is true when the agent is at the end of its path.
- `isTargetReachable` is false when the agent can't reach its target. The agent then goes as close
  to the target as it can.
- `onTargetReached` and `onPathChanged` are called as the agent moves.
- `repathInterval` is the shortest time between two path searches. The agent finds a new path when
  its target changes, and when its region is baked again, for example after an obstacle moves.
- `repath()` makes the agent find a new path in the next update.
- When `autoMove` is false, the agent doesn't move its parent. It only sets its `desiredVelocity`,
  and your game moves the character, for example with physics or steering behaviors.

The agent copies the `target` when you set it. To follow something that moves, set the target again
each time it moves.


### Finding paths

You can also find a path without an agent. Call `region.findPath(from, to, agentType: ...)`. It
returns a `NavigationPath` with `waypoints` and a `status`:

- `complete`: the path goes all the way to `to`.
- `partial`: `to` can't be reached, so the path goes as close to it as it can. This is also the
  status when `to` is inside an obstacle.
- `none`: `from` or `to` is too far from any cell that the agent can walk on. The path has no
  waypoints.

The start and the end of a path don't have to be on a walkable cell. For example, they can be
inside a wall. The path then starts or ends on the closest walkable cell, if that cell is within
`maxSnapDistance`. By default, `maxSnapDistance` is 4 cells. The same happens when the agent
would overlap an obstacle at the start or at the end, for example right next to a wall. When the
path doesn't end at `to`, its status is `partial`, and an agent doesn't call `onTargetReached`.

By default, paths are smoothed. The agent walks in straight lines and only turns where it has to,
like at the corner of an obstacle or at the edge of an area that costs more. Pass `smooth: false`
to get a waypoint at the center of every cell on the path instead. This is useful when your
characters move from tile to tile.

You can also use the grid and the search without any components, with `NavigationBaker.bakeGrid`
and `AStar.findPath`.

In this example, drag the two circles around. The light cells are the cells that the search
looked at:

```{flutter-app}
:sources: ../../examples
:page: path_finding_example
:subfolder: stories/bridge_libraries/flame_navigation
:show: widget code
:width: 480
:height: 320
```


## Areas

Each cell belongs to an area. An area has an id and a cost. Use areas to make some ground more
costly to walk on, or to keep some agents out of it.

- There are 32 walkable areas, with ids from `0` to `31`.
- `NavigationArea.walkable` (0) is the area of the cells that no shape covers.
- `NavigationArea.blocked` is the area of the obstacles.
- Set the cost of each area with `areaCosts` on the region. The cost multiplies the distance walked
  on the area. It can't be less than 1.
- Change the costs later with `region.grid.setAreaCosts`. The region keeps them when it bakes again.
- An agent only walks on the areas in its `NavigationAgentType.areaMask`.

```dart
const mud = 1;
const water = 2;

final region = NavigationRegion(
  bounds: bounds,
  areaCosts: {mud: 4},
  sources: [
    HitboxNavigationSource(world),
    ShapesNavigationSource([
      NavigationPolygon.rect(mudRect, area: mud),
      NavigationPolygon.rect(lakeRect, area: water),
    ]),
  ],
);

// This agent never walks into the water.
final walker = NavigationAgentType(
  radius: 8,
  areaMask: NavigationArea.maskOf([NavigationArea.walkable, mud]),
);
```

A cell belongs to an area when the center of the cell is inside the shape of the area. When two
areas cover the same cell, the last shape wins. Obstacles always win over areas.

In this example, the mud costs 4, and Ember never walks into the water. Tap anywhere to send
Ember there:

```{flutter-app}
:sources: ../../examples
:page: areas_example
:subfolder: stories/bridge_libraries/flame_navigation
:show: widget code
:width: 480
:height: 320
```


## Debugging

You can draw the navigation to see what is going on, like you can with hitboxes. Set `debugMode`
to true on a component:

- A `NavigationRegion` draws its grid.
- A `NavigationAgent` draws its path, its target and its radius.
- A `NavigationObstacle` draws its outline.

The flags in `region.debug` choose what is drawn. You can change them at any time. Agents use the
flags of their region.

```dart
region.debug.flags
  ..clear()
  ..addAll(NavigationDebug.allFlags);
region.debug.clearanceAgentType = const NavigationAgentType(radius: 12);
```

The flags are:

- `bounds`: the outline of the region.
- `grid`: the lines between the cells.
- `blocked`: the blocked cells.
- `areas`: the cells of each area other than 0, with a different color for each area.
- `clearance`: how far each cell is from an obstacle, as a heat map. When `clearanceAgentType` is
  set, it shows the cells where that agent doesn't fit instead.
- `sources`: the outlines of the baked shapes. Compare them with your hitboxes or your map.
- `dirtyRegions`: the parts of the grid that were baked again. They flash for a moment.
- `searchExplored`: the cells that the last search of the region looked at, in `closedColor`. The
  cells that it still had to look at are in `openColor`.
- `path`: the path of each agent, with its waypoints.
- `target`: where each agent is going.
- `radius`: the radius of each agent.
- `desiredVelocity`: the velocity that each agent wants to move at.

By default, `NavigationDebug.defaultFlags` are drawn: `bounds`, `blocked`, `areas`, `path`,
`target` and `radius`. You can also change the color of each flag and the width of the lines in
`NavigationDebug`.

Drawing the navigation is cheap, even for a big region:

- The grid is drawn into a picture. The picture is only drawn again when the grid or the settings
  change.
- The cells for `searchExplored` are only recorded when the flag is on and the region is in debug
  mode.

By default, a region is drawn on top of the rest of the world. Its `priority` is
`NavigationRegion.debugPriority`.
