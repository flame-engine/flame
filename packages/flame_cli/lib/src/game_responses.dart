import 'dart:convert';
import 'dart:typed_data';

/// A two dimensional vector, such as a position, a size or a scale.
typedef Vector2 = ({double x, double y});

/// A rectangle in world coordinates, with its top left corner at `x` and `y`.
typedef WorldRect = ({double x, double y, double width, double height});

/// A rectangle in the pixel coordinates of an image, with its top left corner
/// at `x` and `y`.
typedef PixelRect = ({double x, double y, double width, double height});

/// A game of the app, as the `getGames` service extension reports it.
class const GameInfo({
  required final int id,
  required final String type,

  /// The size of the canvas, or null when the game was not laid out yet.
  required final Vector2? size,

  /// Whether the game is attached to a `GameWidget`.
  required final bool isAttached,

  /// Whether this is the game that the commands go to.
  required final bool isCurrent,
}) {
  factory GameInfo.fromJson(Map<String, dynamic> json) {
    return GameInfo(
      id: json['id'] as int,
      type: json['type'] as String,
      size: _vectorFromJson(json['size']),
      isAttached: json['attached'] as bool? ?? false,
      isCurrent: json['current'] as bool? ?? false,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'type': type,
      'size': size == null ? null : _vectorToJson(size!),
      'attached': isAttached,
      'current': isCurrent,
    };
  }

  @override
  String toString() => '$type (id: $id)';
}

/// A component that the game is asked about, either by its [ComponentId] or
/// by the [ComponentKeyName] of its `ComponentKey`.
sealed class const ComponentReference() {
  /// A reference from a command line value, where a number is an id and any
  /// other value the name of a `ComponentKey`.
  factory ComponentReference.parse(String value) {
    final id = int.tryParse(value);
    return id == null ? ComponentKeyName(value) : ComponentId(id);
  }

  /// The arguments that identify the component in a service extension call.
  Map<String, String> get args;

  /// The reference in the JSON output of a command.
  Object toJson();
}

/// A component given by its id, as the tree command prints it.
class const ComponentId(final int id) extends ComponentReference {
  @override
  Map<String, String> get args => {'id': '$id'};

  @override
  Object toJson() => id;

  @override
  String toString() => '$id';
}

/// A component given by the name of its `ComponentKey`.
class const ComponentKeyName(final String name) extends ComponentReference {
  @override
  Map<String, String> get args => {'key': name};

  @override
  Object toJson() => name;

  @override
  String toString() => name;
}

/// What a key event that is sent to the game does with the key.
enum KeyAction() {
  /// Presses the key down and releases it again.
  press,

  /// Only presses the key down.
  down,

  /// Only releases the key.
  up,
}

/// The attributes that the game reports for a component.
///
/// Every component has a [priority], and a `PositionComponent` additionally
/// has its [position], [size], [angle], [scale] and [anchor].
class const ComponentAttributes({
  final int? priority,
  final Vector2? position,
  final Vector2? size,
  final double? angle,
  final Vector2? scale,
  final String? anchor,
}) {
  factory ComponentAttributes.fromJson(Map<String, dynamic> json) {
    return ComponentAttributes(
      priority: (json['priority'] as num?)?.toInt(),
      position: _vectorFromJson(json['position']),
      size: _vectorFromJson(json['size']),
      angle: (json['angle'] as num?)?.toDouble(),
      scale: _vectorFromJson(json['scale']),
      anchor: json['anchor'] as String?,
    );
  }

  Map<String, Object> toJson() {
    return {
      'priority': ?priority,
      if (position case final position?) 'position': _vectorToJson(position),
      if (size case final size?) 'size': _vectorToJson(size),
      'angle': ?angle,
      if (scale case final scale?) 'scale': _vectorToJson(scale),
      'anchor': ?anchor,
    };
  }
}

/// A titled group of the [properties] of a component, which is either built
/// into Flame or registered by the game with `registerInspector`.
class const ComponentSection({
  required final String title,

  /// Whether the section is built into Flame. A registered section can have the
  /// same title.
  required final bool isBuiltIn,

  /// The properties, which are empty if there is an [error].
  required final List<ComponentProperty> properties,

  /// Why the section could not be read, if that is the case.
  required final String? error,
  required final Map<String, dynamic> _json,
}) {
  factory ComponentSection.fromJson(Map<String, dynamic> json) {
    final title = json['title'] as String;
    final isBuiltIn = json['builtIn'] as bool? ?? false;
    return ComponentSection(
      title: title,
      isBuiltIn: isBuiltIn,
      properties: [
        for (final property in json['properties'] as List? ?? const [])
          ComponentProperty.fromJson(
            property as Map<String, dynamic>,
            section: title,
            isBuiltIn: isBuiltIn,
          ),
      ],
      error: json['error'] as String?,
      json: json,
    );
  }

  /// The section as the game reported it.
  Map<String, Object?> toJson() => _json;
}

/// A property in a [ComponentSection].
class const ComponentProperty({
  required final String name,

  /// The title of the section that the property is in.
  required final String section,

  /// Whether that section is built into Flame.
  required final bool isBuiltIn,

  /// The name of the type, such as `double` or `vector2`.
  required final String type,

  /// The JSON value, which is also null if there is an [error].
  required final Object? value,

  /// Why the value could not be read, if that is the case.
  required final String? error,
  required final bool isEditable,
  required final bool isNullable,

  /// The names of the values that an enum can have, or null for other types.
  required final List<String>? values,
}) {
  factory ComponentProperty.fromJson(
    Map<String, dynamic> json, {
    required String section,
    required bool isBuiltIn,
  }) {
    return ComponentProperty(
      name: json['name'] as String,
      section: section,
      isBuiltIn: isBuiltIn,
      type: json['type'] as String,
      value: json['value'],
      error: json['error'] as String?,
      isEditable: json['editable'] as bool? ?? false,
      isNullable: json['nullable'] as bool? ?? false,
      values: (json['values'] as List?)?.cast<String>(),
    );
  }

  /// The ways to refer to the property on the command line, from the shortest
  /// one to the one that is the least ambiguous.
  List<String> get references => [
    name,
    '$section/$name',
    '${isBuiltIn ? 'built-in' : 'registered'}/$section/$name',
  ];
}

/// A component in the tree that the `getComponentTree` service extension
/// returns, together with its [children].
class const ComponentNode({
  required final int id,
  required final String name,
  required final String toStringText,
  required final bool isPositionComponent,
  final ComponentAttributes attributes = const ComponentAttributes(),
  final List<ComponentNode> children = const [],
}) {
  factory ComponentNode.fromJson(Map<String, dynamic> json) {
    final attributes = json['attributes'] as Map<String, dynamic>?;
    return ComponentNode(
      id: json['id'] as int,
      name: json['name'] as String,
      toStringText: json['toString'] as String? ?? '',
      isPositionComponent: json['isPositionComponent'] as bool? ?? false,
      attributes: attributes == null
          ? const ComponentAttributes()
          : ComponentAttributes.fromJson(attributes),
      children: [
        for (final child in json['children'] as List? ?? const [])
          ComponentNode.fromJson(child as Map<String, dynamic>),
      ],
    );
  }

  /// A copy of this node with other [children].
  ComponentNode withChildren(List<ComponentNode> children) {
    return ComponentNode(
      id: id,
      name: name,
      toStringText: toStringText,
      isPositionComponent: isPositionComponent,
      attributes: attributes,
      children: children,
    );
  }

  Map<String, Object> toJson() {
    return {
      'id': id,
      'name': name,
      'toString': toStringText,
      'isPositionComponent': isPositionComponent,
      'attributes': attributes.toJson(),
      'children': [for (final child in children) child.toJson()],
    };
  }
}

/// What a camera shows, as the `getCamera` and `setCamera` service extensions
/// report it.
class const CameraInfo({
  required final int id,
  required final String name,

  /// The point in the world that the camera is centered on.
  required final Vector2 position,
  required final double zoom,
  required final double angle,

  /// The part of the world that is visible.
  required final WorldRect visibleWorldRect,

  /// Whether the camera follows a component.
  required final bool isFollowing,

  /// Whether the camera was following a component until it was moved by the
  /// request.
  final bool stoppedFollowing = false,
}) {
  factory CameraInfo.fromJson(Map<String, dynamic> json) {
    final rect = (json['visibleWorldRect'] as List).cast<num>();
    return CameraInfo(
      id: json['id'] as int,
      name: json['name'] as String,
      position: _vectorFromJson(json['position'])!,
      zoom: (json['zoom'] as num).toDouble(),
      angle: (json['angle'] as num).toDouble(),
      visibleWorldRect: (
        x: rect[0].toDouble(),
        y: rect[1].toDouble(),
        width: rect[2].toDouble(),
        height: rect[3].toDouble(),
      ),
      isFollowing: json['following'] as bool? ?? false,
      stoppedFollowing: json['stoppedFollowing'] as bool? ?? false,
    );
  }

  Map<String, Object> toJson() {
    final WorldRect(:x, :y, :width, :height) = visibleWorldRect;
    return {
      'id': id,
      'name': name,
      'position': _vectorToJson(position),
      'zoom': zoom,
      'angle': angle,
      'visibleWorldRect': [x, y, width, height],
      'following': isFollowing,
      'stoppedFollowing': stoppedFollowing,
    };
  }
}

/// The details of a single component that the `getComponentInfo` service
/// extension returns.
class const ComponentInfo({
  required final int id,
  required final String name,
  required final String toStringText,
  required final int? parent,
  required final int childCount,
  required final bool debugMode,
  final ComponentAttributes attributes = const ComponentAttributes(),
}) {
  factory ComponentInfo.fromJson(Map<String, dynamic> json) {
    final attributes = json['attributes'] as Map<String, dynamic>?;
    return ComponentInfo(
      id: json['id'] as int,
      name: json['name'] as String,
      toStringText: json['toString'] as String? ?? '',
      parent: json['parent'] as int?,
      childCount: json['childCount'] as int? ?? 0,
      debugMode: json['debugMode'] as bool? ?? false,
      attributes: attributes == null
          ? const ComponentAttributes()
          : ComponentAttributes.fromJson(attributes),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'name': name,
      'toString': toStringText,
      'parent': parent,
      'childCount': childCount,
      'debugMode': debugMode,
      'attributes': attributes.toJson(),
    };
  }
}

/// The overlays that are registered in the game, and the [active] ones that
/// are shown.
class const Overlays({
  required final List<String> registered,
  required final List<String> active,
}) {
  factory Overlays.fromJson(Map<String, dynamic> json) {
    return Overlays(
      registered: (json['overlays'] as List? ?? const []).cast<String>(),
      active: (json['active'] as List? ?? const []).cast<String>(),
    );
  }

  Map<String, Object> toJson() => {'overlays': registered, 'active': active};
}

/// The conditions that choose widgets of the app, which all have to hold.
///
/// Without an [id], [key] or [type] only the texts, buttons and text fields are
/// searched.
class const WidgetQuery({
  final int? id,

  /// The value of the `ValueKey` of the widget.
  final String? key,
  final String? type,

  /// The text that the widget shows, contains or is labeled with.
  final String? text,

  /// The label, hint or placeholder of a text field.
  final String? label,

  /// Whether the [text] and [label] have to match as a whole.
  final bool exact = false,

  /// Which one of the matching widgets is used, counted from 0.
  final int? index,
}) {
  /// The arguments that choose the widgets in a service extension call.
  Map<String, String> get args {
    return {
      'id': ?id?.toString(),
      'key': ?key,
      'type': ?type,
      'text': ?text,
      'label': ?label,
      if (exact) 'exact': 'true',
      'index': ?index?.toString(),
    };
  }

  /// Whether there is no condition, so that all widgets are chosen.
  bool get isEmpty =>
      id == null &&
      key == null &&
      type == null &&
      text == null &&
      label == null;

  @override
  String toString() {
    return [
      if (text != null) 'the text "$text"',
      if (label != null) 'the label "$label"',
      if (key != null) 'the key $key',
      if (type != null) 'the type $type',
      if (id != null) 'the id $id',
    ].join(' and ');
  }
}

/// A Flutter widget on the screen of the app.
///
/// The [position] is the top left corner in logical pixels from the top left
/// corner of the app.
class const WidgetInfo({
  required final int id,

  /// What the widget is: `text`, `button`, `field` or `widget`.
  required final String kind,
  required final String type,
  final String? key,
  final String? text,

  /// The tooltip or the semantic label of a button, or the label, hint or
  /// placeholder of a text field.
  final String? label,

  /// The content of a text field, with dots in place of an obscured text.
  final String? value,
  final Vector2? position,
  final Vector2? size,
  final bool? enabled,
  final bool? checked,
  final bool selected = false,
  final bool? focused,
  final bool visible = true,

  /// Whether a tap reaches the widget, which isn't the case when something
  /// else is in front of it.
  final bool hittable = true,
}) {
  factory WidgetInfo.fromJson(Map<String, dynamic> json) {
    return WidgetInfo(
      id: json['id'] as int,
      kind: json['kind'] as String,
      type: json['type'] as String,
      key: json['key'] as String?,
      text: json['text'] as String?,
      label: json['label'] as String?,
      value: json['value'] as String?,
      position: _vectorFromJson(json['position']),
      size: _vectorFromJson(json['size']),
      enabled: json['enabled'] as bool?,
      checked: json['checked'] as bool?,
      selected: json['selected'] as bool? ?? false,
      focused: json['focused'] as bool?,
      visible: json['visible'] as bool? ?? true,
      hittable: json['hittable'] as bool? ?? true,
    );
  }

  Map<String, Object> toJson() {
    return {
      'id': id,
      'kind': kind,
      'type': type,
      'key': ?key,
      'text': ?text,
      'label': ?label,
      'value': ?value,
      if (position case final position?) 'position': _vectorToJson(position),
      if (size case final size?) 'size': _vectorToJson(size),
      'enabled': ?enabled,
      'checked': ?checked,
      if (selected) 'selected': true,
      'focused': ?focused,
      'visible': visible,
      'hittable': hittable,
    };
  }

  /// The type, the text and the id, for messages.
  @override
  String toString() {
    final name = text ?? label;
    return '$type ${name == null ? '' : '${json.encode(name)} '}(id: $id)';
  }
}

/// A PNG image that the snapshot service extensions rendered.
class const Snapshot(
  /// The encoded PNG image.
  final Uint8List bytes, {

  /// The pixel ratio that the image was rendered with, which is lower than
  /// the requested one when it was scaled down to fit a maximum size. It is
  /// null when the game does not report it.
  final double? pixelRatio,

  /// The width of the image in pixels, when the game reports it.
  final int? width,

  /// The height of the image in pixels, when the game reports it.
  final int? height,

  /// The components that were annotated on the image, or null when the
  /// image was not annotated or the game does not support annotations.
  final List<SnapshotAnnotation>? annotations,
}) {
  factory Snapshot.fromJson(Map<String, dynamic> json) {
    final annotations = json['annotations'] as List?;
    return Snapshot(
      base64Decode(json['snapshot'] as String? ?? ''),
      pixelRatio: (json['pixelRatio'] as num?)?.toDouble(),
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      annotations: annotations == null
          ? null
          : [
              for (final annotation in annotations)
                SnapshotAnnotation.fromJson(
                  annotation as Map<String, dynamic>,
                ),
            ],
    );
  }
}

/// How a snapshot is annotated and how large it may be.
class const SnapshotOptions({
  /// Whether the visible position components are annotated on the image.
  final bool annotate = false,

  /// Only the components whose type matches this regular expression are
  /// annotated, when it is given.
  final String? annotationFilter,

  /// The maximum length in pixels of the longest side of the image.
  final int? maxSize,
}) {
  /// The arguments of the snapshot service extensions for these options.
  Map<String, String> get args {
    return {
      if (annotate) 'annotate': 'true',
      'annotationFilter': ?annotationFilter,
      if (maxSize case final maxSize?) 'maxSize': '$maxSize',
    };
  }
}

/// A component that was annotated on a snapshot, with its [box] in the pixel
/// coordinates of the image.
class const SnapshotAnnotation({
  required final int id,
  required final String name,
  required final PixelRect box,
}) {
  factory SnapshotAnnotation.fromJson(Map<String, dynamic> json) {
    final box = (json['box'] as List).cast<num>();
    return SnapshotAnnotation(
      id: json['id'] as int,
      name: json['name'] as String,
      box: (
        x: box[0].toDouble(),
        y: box[1].toDouble(),
        width: box[2].toDouble(),
        height: box[3].toDouble(),
      ),
    );
  }

  Map<String, Object> toJson() {
    return {
      'id': id,
      'name': name,
      'box': [box.x, box.y, box.width, box.height],
    };
  }
}

Vector2? _vectorFromJson(Object? json) {
  if (json is! List || json.length != 2) {
    return null;
  }
  return (x: (json[0] as num).toDouble(), y: (json[1] as num).toDouble());
}

List<double> _vectorToJson(Vector2 vector) => [vector.x, vector.y];
