import 'dart:convert';
import 'dart:developer';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/built_in_inspectors.dart';
import 'package:flame/src/devtools/component_inspector.dart';
import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:meta/meta.dart';

/// The [ComponentInspectorConnector] reports the sections that the
/// [builtInInspectors] and the registered [inspectors] return for a component
/// to the devtools extension, and changes the properties in them.
class ComponentInspectorConnector() extends DevToolsConnector {
  /// The title of the section that is reported when an inspector throws, since
  /// the title of its own section isn't known then.
  static const _failedInspectorTitle = 'Failed inspector';

  /// The registered inspectors, in the order that their sections are shown.
  final inspectors = <ComponentInspector>{};

  @override
  void init() {
    registerGameExtension(
      'ext.flame_devtools.getComponentInspectors',
      (game, parameters) => getSections(parameters, game),
    );
    registerGameExtension(
      'ext.flame_devtools.setComponentInspectorProperty',
      (game, parameters) => setProperty(parameters, game),
    );
  }

  /// Returns the sections of the component with the `id` in [parameters].
  ///
  /// The sections that are built into Flame come first and are marked with
  /// `builtIn`, since a registered section can have the same title.
  ///
  /// If an inspector throws, or its section can't be told apart from another
  /// one or has properties that can't be told apart, then its section has an
  /// `error` instead of the `properties`. If the getter of a property throws,
  /// only that property has an `error`, instead of its `value`.
  @visibleForTesting
  Future<ServiceExtensionResponse> getSections(
    Map<String, String> parameters, [
    FlameGame? target,
  ]) async {
    final game = target ?? this.game;
    final id = int.tryParse(parameters['id'] ?? '');
    final component = findComponent<Component>(id, game: game);
    if (component == null) {
      return _invalidParams('No component found with id: $id');
    }

    final builtInTitles = <String>{};
    final titles = <String>{};
    return ServiceExtensionResponse.result(
      json.encode({
        'id': id,
        'sections': [
          for (final inspector in builtInInspectors)
            if (_describeSection(inspector, component, builtInTitles)
                case final section?)
              {...section, 'builtIn': true},
          for (final inspector in inspectors)
            ?_describeSection(inspector, component, titles),
        ],
      }),
    );
  }

  /// Describes the section that [inspector] returns for [component], and adds
  /// its title to the [titles] of the sections before it.
  Map<String, Object?>? _describeSection(
    ComponentInspector inspector,
    Component component,
    Set<String> titles,
  ) {
    var title = _failedInspectorTitle;
    try {
      final section = inspector(component);
      if (section == null) {
        return null;
      }
      title = section.title;
      if (!titles.add(title)) {
        return {
          'title': title,
          'error': 'Another section has the same title.',
        };
      }
      final names = <String>{};
      for (final property in section.properties) {
        if (!names.add(property.name)) {
          return {
            'title': title,
            'error': 'More than one property is named ${property.name}.',
          };
        }
      }
      return {
        'title': title,
        'properties': [
          for (final property in section.properties) property.toJson(),
        ],
      };
    } on Object catch (error) {
      return {'title': title, 'error': '$error'};
    }
  }

  /// Sets the `property` in the `section` in [parameters], of the component
  /// with the `id`, to the `value`, or to null if `is_null` is true.
  ///
  /// The section is one of the registered ones, unless `builtIn` is `true`.
  @visibleForTesting
  Future<ServiceExtensionResponse> setProperty(
    Map<String, String> parameters, [
    FlameGame? target,
  ]) async {
    final game = target ?? this.game;
    final id = int.tryParse(parameters['id'] ?? '');
    final sectionTitle = parameters['section'];
    final propertyName = parameters['property'];
    final isNull = parameters['is_null'] == 'true';
    final value = isNull ? null : parameters['value'];
    final isBuiltIn = parameters['builtIn'] == 'true';

    final component = findComponent<Component>(id, game: game);
    if (component == null) {
      return _invalidParams('No component found with id: $id');
    }
    if (value == null && !isNull) {
      return _invalidParams('Missing the value parameter.');
    }
    final section = _findSection(
      isBuiltIn ? builtInInspectors : inspectors,
      component,
      sectionTitle,
    );
    if (section == null) {
      return _invalidParams(
        'The component with id $id has no '
        '${isBuiltIn ? 'built-in ' : ''}section: $sectionTitle',
      );
    }
    final property = section.properties
        .where((property) => property.name == propertyName)
        .firstOrNull;
    if (property == null) {
      return _invalidParams(
        'The section $sectionTitle has no property: $propertyName',
      );
    }

    try {
      final error = await property.write(value);
      if (error != null) {
        return _invalidParams(error);
      }
    } on Object catch (error) {
      return _invalidParams('Could not set $propertyName: $error');
    }

    // A paused game doesn't repaint by itself, so it is repainted here to
    // show the change.
    if (game.isPaused && game.isAttached) {
      game.renderBox.markNeedsPaint();
    }
    return ServiceExtensionResponse.result(
      json.encode({
        'id': id,
        'section': sectionTitle,
        'property': propertyName,
        'value': value,
      }),
    );
  }

  InspectorSection? _findSection(
    Iterable<ComponentInspector> inspectors,
    Component component,
    String? title,
  ) {
    for (final inspector in inspectors) {
      try {
        final section = inspector(component);
        if (section != null && section.title == title) {
          return section;
        }
      } on Object {
        // An inspector that throws is reported by [getSections], and it
        // shouldn't prevent the properties of the other ones from being set.
      }
    }
    return null;
  }

  ServiceExtensionResponse _invalidParams(String detail) {
    return ServiceExtensionResponse.error(
      ServiceExtensionResponse.invalidParams,
      detail,
    );
  }
}
