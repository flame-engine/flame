import 'package:examples/commons/commons.dart';
import 'package:examples/commons/example_use_case.dart';
import 'package:examples/stories/bridge_libraries/flame_navigation/agent_sizes_example.dart';
import 'package:examples/stories/bridge_libraries/flame_navigation/areas_example.dart';
import 'package:examples/stories/bridge_libraries/flame_navigation/click_to_move_example.dart';
import 'package:examples/stories/bridge_libraries/flame_navigation/obstacles_example.dart';
import 'package:examples/stories/bridge_libraries/flame_navigation/path_finding_example.dart';
import 'package:flame/game.dart';
import 'package:widgetbook/widgetbook.dart';

String _link(String example) {
  return baseLink('bridge_libraries/flame_navigation/$example');
}

WidgetbookComponent flameNavigationStories() {
  return WidgetbookComponent(
    name: 'flame_navigation',
    useCases: [
      ExampleUseCase(
        name: 'Click to move',
        builder: (_) => GameWidget(game: ClickToMoveExample()),
        codeLink: _link('click_to_move_example.dart'),
        info: ClickToMoveExample.description,
      ),
      ExampleUseCase(
        name: 'Agents of different sizes',
        builder: (_) => GameWidget(game: AgentSizesExample()),
        codeLink: _link('agent_sizes_example.dart'),
        info: AgentSizesExample.description,
      ),
      ExampleUseCase(
        name: 'Areas and costs',
        builder: (_) => GameWidget(game: AreasExample()),
        codeLink: _link('areas_example.dart'),
        info: AreasExample.description,
      ),
      ExampleUseCase(
        name: 'Obstacles that move',
        builder: (_) => GameWidget(game: ObstaclesExample()),
        codeLink: _link('obstacles_example.dart'),
        info: ObstaclesExample.description,
      ),
      ExampleUseCase(
        name: 'Finding paths',
        builder: (_) => GameWidget(game: PathFindingExample()),
        codeLink: _link('path_finding_example.dart'),
        info: PathFindingExample.description,
      ),
    ],
  );
}
