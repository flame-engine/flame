import 'dart:ui';

import 'package:flame_navigation/flame_navigation.dart';

/// Bakes a grid of 1x1 cells from rows of text, where `#` is an obstacle, a
/// digit is a cell of that area and anything else is walkable.
NavigationGrid gridFromText(
  List<String> lines, {
  Map<int, double> areaCosts = const {},
  int maxClearanceCells = 32,
}) {
  final shapes = <NavigationShape>[];
  for (var y = 0; y < lines.length; y++) {
    for (var x = 0; x < lines[y].length; x++) {
      final char = lines[y][x];
      final rect = Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1);
      if (char == '#') {
        shapes.add(NavigationPolygon.rect(rect));
      } else if (int.tryParse(char) case final area?) {
        shapes.add(NavigationPolygon.rect(rect, area: area));
      }
    }
  }
  return NavigationBaker.bakeGrid(
    bounds: Rect.fromLTWH(
      0,
      0,
      lines[0].length.toDouble(),
      lines.length.toDouble(),
    ),
    cellSize: 1,
    shapes: shapes,
    areaCosts: areaCosts,
    maxClearanceCells: maxClearanceCells,
  );
}

/// The grid as rows of text, with `#` for blocked cells, the area id for
/// other areas and `.` for walkable cells.
List<String> gridToText(NavigationGrid grid) => [
  for (var y = 0; y < grid.rows; y++)
    [
      for (var x = 0; x < grid.columns; x++)
        switch (grid.areas[grid.indexOf(x, y)]) {
          NavigationArea.blocked => '#',
          NavigationArea.walkable => '.',
          final area => '$area',
        },
    ].join(),
];
