import 'package:flame/src/devtools/widget_info.dart';
import 'package:flutter/widgets.dart';

/// Reads the texts, the buttons and the text fields from the widget tree of
/// the app, in the order in which they are in the tree.
///
/// Flame doesn't depend on the Material and Cupertino libraries, so the
/// widgets are recognized by what they are built from: a button by its
/// semantics or its [GestureDetector], and a text field by its
/// [EditableText]. That also covers the widgets of the app itself and of
/// other packages.
///
/// The parts of the tree that are offstage, such as the pages below the
/// current one, are left out.
class WidgetReader() {
  this {
    final root = WidgetsBinding.instance.rootElement;
    if (root != null) {
      _visit(root, const _Scope());
    }
    for (final item in _items) {
      final info = item.build();
      if (info != null) {
        items.add(info);
        _infos[info.element] = info;
      }
    }
  }

  /// The texts, buttons and fields in the tree.
  final items = <WidgetInfo>[];

  final _items = <_Item>[];
  final _infos = Map<Element, WidgetInfo>.identity();

  /// The elements in the order of the tree, together with the index after
  /// their last descendant.
  final _elements = <Element>[];
  final _ends = <int>[];

  /// The texts by the index of the element that shows them.
  final _texts = <(int, String)>[];

  /// The names of the widgets that wrap an [EditableText].
  static const _fieldTypes = {
    'TextField',
    'TextFormField',
    'CupertinoTextField',
    'CupertinoTextFormFieldRow',
  };

  /// The widgets that are used to build others, which say nothing about what
  /// a button is.
  static const _structuralTypes = {
    'Actions',
    'Builder',
    'Focus',
    'FocusableActionDetector',
    'KeyedSubtree',
    'ListenableBuilder',
    'RawTooltip',
    'Shortcuts',
    'StatefulBuilder',
    'Tooltip',
  };

  /// Finds the elements that [test] holds for, and describes them with the
  /// texts within them.
  List<WidgetInfo> where(bool Function(Element element) test) {
    return [
      for (var i = 0; i < _elements.length; i++)
        if (test(_elements[i])) _infos[_elements[i]] ?? _describe(i),
    ];
  }

  /// The text fields that are in [info], or [info] itself if it is a part of
  /// one.
  Iterable<WidgetInfo> fieldsOf(WidgetInfo info) {
    final fields = within(info).where((item) => item.kind == WidgetKind.field);
    return fields.isEmpty && info.editable != null ? [info] : fields;
  }

  /// The items that are [info] itself or are within it.
  Iterable<WidgetInfo> within(WidgetInfo info) {
    final index = _elements.indexWhere((e) => identical(e, info.element));
    final elements = Set<Element>.identity()
      ..addAll(_elements.getRange(index, _ends[index]));
    return items.where((item) => elements.contains(item.element));
  }

  WidgetInfo _describe(int index) {
    final editable = _findEditable(_elements[index]);
    return WidgetInfo(
      element: _elements[index],
      kind: WidgetKind.widget,
      texts: [
        for (final (textIndex, text) in _texts)
          if (textIndex >= index && textIndex < _ends[index]) text,
      ],
      enabled: editable == null || !_isDisabled(editable),
      editable: editable,
    );
  }

  void _visit(Element element, _Scope scope) {
    final index = _elements.length;
    _elements.add(element);
    _ends.add(index);
    _visitChildren(element, _read(element, scope));
    _ends[index] = _elements.length;
  }

  void _visitChildren(Element element, _Scope? scope) {
    if (scope != null) {
      element.debugVisitOnstageChildren((child) => _visit(child, scope));
    }
  }

  /// Adds what [element] is to the items, and returns the scope for its
  /// children, or null if there is nothing of interest in them.
  _Scope? _read(Element element, _Scope scope) {
    final widget = element.widget;
    switch (widget) {
      case ModalBarrier():
        return null;
      case Icon():
        scope.button?.addLabel(widget.semanticLabel);
        return null;
      case Text():
        return scope.copyWith(textElement: element);
      case RichText():
        final text = widget.text
            .toPlainText(
              includeSemanticsLabels: false,
              includePlaceholders: false,
            )
            .trim();
        _addText(scope.textElement ?? element, text, scope);
        return scope.copyWith(textElement: element);
      case Semantics():
        return _readSemantics(element, widget, scope);
      case GestureDetector():
        final isTappable =
            (widget.onTap ?? widget.onTapUp ?? widget.onTapDown) != null;
        return isTappable ? _enterButton(element, scope) : scope;
      case EditableText():
        if (scope.field == null) {
          _addField(element, scope);
        }
        return null;
    }

    final type = widget.runtimeType.toString();
    if (scope.field == null && _fieldTypes.contains(type)) {
      final field = _addField(element, scope);
      return field == null ? scope : _Scope(field: field);
    }
    if (type == 'SelectableText') {
      final editable = _findEditable(element);
      if (editable != null) {
        _addText(element, editable.textEditingValue.text.trim(), scope);
        return null;
      }
    }
    return scope;
  }

  void _addText(Element element, String text, _Scope scope) {
    if (text.isEmpty) {
      return;
    }
    _texts.add((_elements.length - 1, text));
    final field = scope.field;
    if (field != null && scope.button == null) {
      field.label ??= text;
      if (field.label == text) {
        return;
      }
    }
    _items.add(_TextItem(element, text, scope.button));
    scope.button?.texts.add(text);
  }

  _FieldItem? _addField(Element element, _Scope scope) {
    final editable = _findEditable(element);
    if (editable == null) {
      return null;
    }
    scope.button?.markAsContainer();
    final field = _FieldItem(element, editable, _findFieldLabel(element));
    _items.add(field);
    return field;
  }

  _Scope _readSemantics(Element element, Semantics widget, _Scope scope) {
    final properties = widget.properties;
    final isButton =
        (properties.button ?? false) ||
        (properties.link ?? false) ||
        properties.checked != null ||
        properties.toggled != null;
    final inner = isButton ? _enterButton(element, scope) : scope;
    final button = inner.button;
    if (button != null) {
      button
        ..addLabel(properties.label)
        ..addLabel(properties.tooltip)
        ..checked ??= properties.checked ?? properties.toggled
        ..isSelected |= properties.selected ?? false
        ..isEnabled &= properties.enabled ?? true;
    }
    return inner;
  }

  /// The scope within the button that the tappable [element] belongs to, which
  /// is the current one if the element is only a part of it.
  _Scope _enterButton(Element element, _Scope scope) {
    final named = _findNamed(element);
    for (var button = scope.button; button != null; button = button.parent) {
      if (identical(button.element, named)) {
        return scope;
      }
    }
    final current = scope.button;
    if (current != null && _hasSameBounds(current.element, element)) {
      return scope;
    }
    current?.markAsContainer();
    final button = _ButtonItem(named, current);
    _items.add(button);
    return scope.copyWith(button: button);
  }

  /// Finds the widget that [element] is an implementation detail of.
  ///
  /// This is the closest ancestor that was created by the code of the app, for
  /// example a `FilledButton`, or if that is something larger, like the
  /// `TabBar` around a tab, the closest widget with a public name.
  static Element _findNamed(Element element) {
    if (_isCreatedByApp(element.widget)) {
      return element;
    }
    Element? created;
    Element? public;
    element.visitAncestorElements((ancestor) {
      if (!_hasSameBounds(ancestor, element)) {
        return false;
      }
      final widget = ancestor.widget;
      if (_isCreatedByApp(widget)) {
        created = ancestor;
        return false;
      }
      final type = widget.runtimeType.toString();
      if (public == null &&
          (widget is StatelessWidget || widget is StatefulWidget) &&
          !type.startsWith('_') &&
          !_structuralTypes.contains(type.split('<').first)) {
        public = ancestor;
      }
      return true;
    });
    return created ?? public ?? element;
  }

  static final _creationLocations = InspectorSerializationDelegate(
    service: WidgetInspectorService.instance,
  );

  /// The files of Flutter, of the packages that Material and Cupertino were
  /// moved to, and of the packages in the pub cache.
  static final _packageFile = RegExp(
    r'[/\\]packages[/\\]flutter[/\\]lib[/\\]'
    r'|[/\\](?:material|cupertino)_ui(?:-[^/\\]+)?[/\\]lib[/\\]'
    r'|[/\\]hosted[/\\]pub\.dev[/\\]|[/\\]\.pub-cache[/\\]',
  );

  /// Whether [widget] was created by the code of the app and not by a package,
  /// which is unknown and false if the app was built without
  /// `--track-widget-creation`.
  static bool _isCreatedByApp(Widget widget) {
    final location = _creationLocations.additionalNodeProperties(
      widget.toDiagnosticsNode(),
    )['creationLocation'];
    return location is Map && !_packageFile.hasMatch('${location['file']}');
  }

  /// Whether [a] and [b] cover the same area, except for the margin that is
  /// added to small buttons to make them easier to tap.
  static bool _hasSameBounds(Element a, Element b) {
    const margin = 16;
    final aRect = WidgetGeometry.of(a)?.rect;
    final bRect = WidgetGeometry.of(b)?.rect;
    return aRect != null &&
        bRect != null &&
        (aRect.width - bRect.width).abs() <= margin &&
        (aRect.height - bRect.height).abs() <= margin;
  }

  static EditableTextState? _findEditable(Element element) {
    if (element case StatefulElement(:final EditableTextState state)) {
      return state;
    }
    EditableTextState? result;
    element.debugVisitOnstageChildren((child) {
      result ??= _findEditable(child);
    });
    return result;
  }

  /// Whether the text field around [editable] is disabled, and not only
  /// read-only, in which case it can still react to taps.
  ///
  /// The fields of Material and Cupertino make the [EditableText] read-only and
  /// ignore the pointers when they are disabled.
  static bool _isDisabled(EditableTextState editable) {
    if (!editable.widget.readOnly) {
      return false;
    }
    var isIgnoring = false;
    var isInField = false;
    editable.context.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      if (widget is IgnorePointer && widget.ignoring) {
        isIgnoring = true;
      }
      isInField = _fieldTypes.contains(widget.runtimeType.toString());
      return !isInField;
    });
    return isInField && isIgnoring;
  }

  /// Reads the label of a Material or Cupertino text field, without depending
  /// on those libraries.
  static String? _findFieldLabel(Element element) {
    final type = element.widget.runtimeType.toString();
    if (type == 'TextField') {
      final decoration = _property(
        () => (element.widget as dynamic).decoration as Object?,
      );
      return _property(() => (decoration as dynamic).labelText as String?) ??
          _property(() => (decoration as dynamic).hintText as String?);
    }
    if (type == 'CupertinoTextField') {
      return _property(
        () => (element.widget as dynamic).placeholder as String?,
      );
    }
    String? label;
    element.debugVisitOnstageChildren((child) {
      label ??= _findFieldLabel(child);
    });
    return label;
  }

  static T? _property<T>(T? Function() read) {
    try {
      return read();
    } on Error {
      // The widget only has the same name as the one from Flutter.
      return null;
    }
  }
}

/// What the element that is being visited is a part of.
class const _Scope({
  final _ButtonItem? button,
  final _FieldItem? field,
  final Element? textElement,
}) {
  _Scope copyWith({_ButtonItem? button, Element? textElement}) {
    return _Scope(
      button: button ?? this.button,
      field: field,
      textElement: textElement ?? this.textElement,
    );
  }
}

sealed class _Item(final Element element) {
  /// Describes the item, or returns null if it is a part of another one.
  WidgetInfo? build();
}

class _TextItem(super.element, final String text, final _ButtonItem? button)
    extends _Item {
  @override
  WidgetInfo? build() {
    final button = this.button;
    return button == null || button.isContainer
        ? WidgetInfo(element: element, kind: WidgetKind.text, texts: [text])
        : null;
  }
}

class _FieldItem(super.element, final EditableTextState editable, this.label)
    extends _Item {
  String? label;

  @override
  WidgetInfo build() {
    return WidgetInfo(
      element: element,
      kind: WidgetKind.field,
      label: label,
      enabled: !WidgetReader._isDisabled(editable),
      editable: editable,
    );
  }
}

class _ButtonItem(super.element, final _ButtonItem? parent) extends _Item {
  final texts = <String>[];
  final _labels = <String>{};
  bool isEnabled = true;
  bool isSelected = false;
  bool? checked;

  /// Whether there are other buttons or fields within this one. Its texts are
  /// then listed on their own, since it can be as large as the whole page,
  /// for example when it hides the keyboard on a tap.
  bool isContainer = false;

  void markAsContainer() {
    isContainer = true;
    parent?.markAsContainer();
  }

  void addLabel(String? label) {
    if (label != null && label.isNotEmpty) {
      _labels.add(label);
    }
  }

  @override
  WidgetInfo build() {
    return WidgetInfo(
      element: element,
      kind: WidgetKind.button,
      texts: isContainer ? const [] : texts,
      label: _labels.isEmpty ? null : _labels.join(' '),
      enabled: isEnabled,
      checked: checked,
      selected: isSelected,
    );
  }
}
