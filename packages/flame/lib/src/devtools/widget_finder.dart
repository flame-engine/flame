import 'package:flame/src/devtools/widget_info.dart';
import 'package:flame/src/devtools/widget_reader.dart';
import 'package:flutter/widgets.dart';

/// Finds widgets for the service extensions that read and use them.
///
/// All of the conditions that are given have to hold. Without an [id], a [key]
/// or a [type] the texts, buttons and fields are searched, and with one of
/// them every widget in the tree.
class WidgetFinder({
  final int? id,

  /// The value of the [ValueKey] of the widget.
  final String? key,

  /// The type of the widget, where the type arguments can be left out.
  final String? type,

  /// A text that the widget shows or contains, its label, or the content of a
  /// text field, without regard to case.
  ///
  /// The widgets that have exactly this text are found, and if there are none,
  /// and [exact] isn't set, the ones that have it as a part of their text.
  final String? text,

  /// The label, hint or placeholder of a text field, which is compared like
  /// the [text].
  final String? label,
  final bool exact = false,

  /// Which one of the widgets that were found to use, counted from 0.
  final int? index,
}) {
  /// Parses the finder from the parameters of a service extension.
  ///
  /// Throws a [FormatException] with a message that can be shown to the user
  /// if one of them is invalid.
  factory WidgetFinder.parse(Map<String, String> parameters) {
    int? integer(String name) {
      final value = parameters[name];
      final result = value == null ? null : int.tryParse(value);
      if (value != null && (result == null || result < 0)) {
        throw FormatException(
          'The $name has to be a non-negative integer, got $value.',
        );
      }
      return result;
    }

    return WidgetFinder(
      id: integer('id'),
      key: parameters['key'],
      type: parameters['type'],
      text: parameters['text'],
      label: parameters['label'],
      exact: parameters['exact'] == 'true',
      index: integer('index'),
    );
  }

  /// Whether the finder has no condition, so that it finds everything.
  bool get isEmpty =>
      id == null &&
      key == null &&
      type == null &&
      text == null &&
      label == null;

  String get description {
    return [
      if (text != null) 'the text "$text"',
      if (label != null) 'the label "$label"',
      if (key != null) 'the key $key',
      if (type != null) 'the type $type',
      if (id != null) 'the id $id',
    ].join(' and ');
  }

  /// Finds the widgets in the order of the tree, regardless of the [index].
  ///
  /// Widgets that aren't visible, for example because they are scrolled out of
  /// view, are only included with [includeOffScreen], and with [fieldsOnly]
  /// only the text fields that are among or within them.
  List<WidgetInfo> find({
    bool includeOffScreen = false,
    bool fieldsOnly = false,
  }) {
    final reader = WidgetReader();
    final isAny = id == null && key == null && type == null;
    var found = (isAny ? reader.items : reader.where(_matches))
        .expand((info) => fieldsOnly ? reader.fieldsOf(info) : [info])
        .toSet()
        .where(
          (info) => includeOffScreen || (info.geometry?.isVisible ?? false),
        )
        .toList();
    if (text case final text?) {
      found = _withText(
        found,
        text,
        (info) => [
          ...info.searchableTexts,
          if (!isAny)
            for (final item in reader.within(info)) ...item.searchableTexts,
        ],
      );
    }
    if (label case final label?) {
      found = _withText(
        found,
        label,
        (info) => [
          for (final item in [info, if (!isAny) ...reader.within(info)])
            if (item.kind == WidgetKind.field) ?item.label,
        ],
      );
    }
    return found;
  }

  List<WidgetInfo> _withText(
    List<WidgetInfo> infos,
    String text,
    List<String> Function(WidgetInfo info) read,
  ) {
    final wanted = text.trim().toLowerCase();
    List<WidgetInfo> where(bool Function(String text) test) {
      return [
        for (final info in infos)
          if (read(info).any((text) => test(text.toLowerCase()))) info,
      ];
    }

    final equal = where((text) => text == wanted);
    return equal.isNotEmpty || exact
        ? equal
        : where((text) => text.contains(wanted));
  }

  bool _matches(Element element) {
    final widget = element.widget;
    final widgetType = widget.runtimeType.toString();
    return (id == null || element.hashCode == id) &&
        (key == null || WidgetInfo.keyOf(widget) == key) &&
        (type == null ||
            widgetType == type ||
            widgetType.split('<').first == type);
  }

  /// Finds the one widget that input should go to.
  ///
  /// If several widgets match and there is no [index], the only one that isn't
  /// covered by something else is used. Returns an error message instead if
  /// that isn't exactly one. With [fieldsOnly] only the text fields are
  /// considered.
  ({WidgetInfo? widget, String? error}) findSingle({bool fieldsOnly = false}) {
    final noun = fieldsOnly ? 'text field' : 'widget';
    var found = find(fieldsOnly: fieldsOnly);
    if (found.isEmpty) {
      found = find(fieldsOnly: fieldsOnly, includeOffScreen: true);
    }
    final filter = isEmpty ? '' : ' with $description';
    if (found.isEmpty) {
      return (widget: null, error: 'No $noun$filter was found.');
    }

    final index = this.index;
    if (index != null) {
      return index < found.length
          ? (widget: found[index], error: null)
          : (
              widget: null,
              error:
                  'There is no $noun$filter at the index $index, '
                  '${found.length} were found.',
            );
    }
    if (found.length == 1) {
      return (widget: found.single, error: null);
    }
    final hittable = found
        .where((info) => info.geometry?.isHittable ?? false)
        .toList();
    if (hittable.length == 1) {
      return (widget: hittable.single, error: null);
    }
    final candidates = found.take(10).map((info) {
      final text = info.searchableTexts.firstOrNull;
      return '${info.type}${text == null ? '' : ' "$text"'} (id: ${info.id})';
    });
    return (
      widget: null,
      error:
          'Found ${found.length} ${noun}s$filter, choose one of them with its '
          'id or index: ${candidates.join(', ')}'
          '${found.length > 10 ? ' and more' : ''}.',
    );
  }
}
