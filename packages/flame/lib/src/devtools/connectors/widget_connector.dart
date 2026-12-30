import 'dart:convert';
import 'dart:developer';
import 'dart:math';
import 'dart:ui' show Image;

import 'package:flame/src/devtools/dev_tools_connector.dart';
import 'package:flame/src/devtools/snapshot_annotations.dart';
import 'package:flame/src/devtools/widget_finder.dart';
import 'package:flame/src/devtools/widget_info.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Image;

/// The [WidgetConnector] is responsible for reading, tapping and filling in
/// the Flutter widgets of the app, such as menus, forms and dialogs that are
/// around or on top of the game, and for rendering the whole app to an image.
///
/// It isn't about a game, so it also works when the app doesn't show one.
/// Positions are in logical pixels from the top left corner of the app, and
/// the parameters that choose a widget are described in [WidgetFinder].
class WidgetConnector() extends DevToolsConnector {
  /// The handlers of the service extensions, by their name.
  @visibleForTesting
  final extensions =
      <
        String,
        Future<ServiceExtensionResponse> Function(
          Map<String, String> parameters,
        )
      >{};

  /// Whether the widgets of the app have been built.
  static bool get isAppShown {
    return BindingBase.debugBindingType() != null &&
        WidgetsBinding.instance.rootElement != null;
  }

  // Far away from the pointers of Flutter, which are counted from 1.
  static int _nextPointer = 1 << 24;

  @override
  void init() {
    // Get the texts, buttons and fields, or the widgets that are searched for.
    _register('ext.flame_devtools.getWidgets', (parameters) async {
      final widgets = WidgetFinder.parse(
        parameters,
      ).find(includeOffScreen: parameters['offScreen'] == 'true');
      return {
        'widgets': [for (final widget in widgets) widget.toJson()],
      };
    });

    // Tap the position x, y or a widget.
    _register('ext.flame_devtools.tapWidget', (parameters) async {
      if (parameters.containsKey('x') || parameters.containsKey('y')) {
        final x = double.tryParse(parameters['x'] ?? '');
        final y = double.tryParse(parameters['y'] ?? '');
        if (x == null || y == null || !x.isFinite || !y.isFinite) {
          throw const FormatException(
            'The x and y parameters have to be numbers.',
          );
        }
        tapAt(Offset(x, y));
        return {
          'position': [x, y],
        };
      }

      final widget = await _findTarget(WidgetFinder.parse(parameters));
      final json = widget.toJson();
      final position = tap(widget);
      return {
        'position': [position.dx, position.dy],
        'widget': json,
      };
    });

    // Replace the text of a text field, which is the focused one by default.
    // The text parameter is the new one, so the text that the field is searched
    // by is called currentText.
    _register('ext.flame_devtools.enterText', (parameters) async {
      final text = parameters['text'];
      if (text == null) {
        throw const FormatException('Missing text parameter.');
      }
      final finder = WidgetFinder.parse({
        for (final MapEntry(:key, :value) in parameters.entries)
          if (key != 'text') key == 'currentText' ? 'text' : key: value,
      });
      final field = finder.isEmpty && finder.index == null
          ? focusedField()
          : await _findTarget(finder, fieldsOnly: true);
      return {
        'widget': await enterText(
          field,
          text,
          submit: parameters['submit'] == 'true',
        ),
      };
    });

    // Render everything that the app shows.
    _register('ext.flame_devtools.getAppSnapshot', (parameters) async {
      final pixelRatio = double.tryParse(parameters['pixelRatio'] ?? '1');
      if (pixelRatio == null || !pixelRatio.isFinite || pixelRatio <= 0) {
        throw FormatException(
          'pixelRatio has to be a positive number, '
          'got ${parameters['pixelRatio']}.',
        );
      }
      final effectivePixelRatio = SnapshotOptions.parse(
        parameters,
      ).fitPixelRatio(pixelRatio, _renderView.size);
      final image = await snapshotApp(pixelRatio: effectivePixelRatio);
      final width = image.width;
      final height = image.height;
      return {
        'snapshot': await encodePng(image),
        'width': width,
        'height': height,
        'pixelRatio': effectivePixelRatio,
      };
    });
  }

  /// Registers the service extension [name], where a [FormatException] in the
  /// [handler] is an error in the parameters.
  void _register(
    String name,
    Future<Map<String, Object?>> Function(Map<String, String> parameters)
    handler,
  ) {
    Future<ServiceExtensionResponse> handle(
      Map<String, String> parameters,
    ) async {
      if (!isAppShown) {
        return ServiceExtensionResponse.error(
          ServiceExtensionResponse.extensionError,
          'The app does not show any widgets yet.',
        );
      }
      try {
        // An earlier request can have changed what the next frame shows.
        await _nextFrame();
        return ServiceExtensionResponse.result(
          json.encode(await handler(parameters)),
        );
      } on FormatException catch (error) {
        return ServiceExtensionResponse.error(
          ServiceExtensionResponse.invalidParams,
          error.message,
        );
      } on Object catch (error, stackTrace) {
        // On the web the request would otherwise fail without a readable error.
        return ServiceExtensionResponse.error(
          ServiceExtensionResponse.extensionError,
          '$error\n$stackTrace',
        );
      }
    }

    extensions[name] = handle;
    registerExtension(name, (_, parameters) => handle(parameters));
  }

  /// Waits until the changes that were made to the widgets are shown.
  ///
  /// There are no frames while the app is in the background, so this doesn't
  /// wait for long.
  static Future<void> _nextFrame() {
    return WidgetsBinding.instance.endOfFrame.timeout(
      const Duration(milliseconds: 500),
      onTimeout: () {},
    );
  }

  /// The view that positions are in, which is the only one in most apps.
  static RenderView get _renderView {
    final binding = WidgetsBinding.instance;
    final implicitView = binding.platformDispatcher.implicitView;
    return binding.renderViews.firstWhere(
      (view) => view.flutterView == implicitView,
      orElse: () => binding.renderViews.first,
    );
  }

  /// Finds the widget that input should go to, and scrolls it into view if it
  /// isn't visible.
  static Future<WidgetInfo> _findTarget(
    WidgetFinder finder, {
    bool fieldsOnly = false,
  }) async {
    if (finder.isEmpty && finder.index == null) {
      throw const FormatException(
        'Pass a position, or the text, key, type, id or index of a widget.',
      );
    }
    await _scrollTo(finder, fieldsOnly: fieldsOnly);
    final (:widget, :error) = finder.findSingle(fieldsOnly: fieldsOnly);
    if (widget == null) {
      throw FormatException(error!);
    }
    if (!(widget.geometry?.isVisible ?? false)) {
      await Scrollable.ensureVisible(widget.element, alignment: 0.5);
      await _nextFrame();
    }

    final name = '${widget.type} (id: ${widget.id})';
    final geometry = widget.geometry;
    if (geometry == null || !geometry.isVisible) {
      throw FormatException('The widget $name is not visible.');
    }
    if (!geometry.isHittable) {
      final Offset(:dx, :dy) = geometry.target;
      throw FormatException(
        'The widget $name can not be tapped at $dx,$dy, it either ignores '
        'taps or something else, like a dialog, is in front of it.',
      );
    }
    if (!widget.enabled) {
      throw FormatException('The widget $name is disabled.');
    }
    if (fieldsOnly && widget.isReadOnly) {
      throw FormatException('The widget $name is read-only.');
    }
    return widget;
  }

  /// Scrolls through the scrollable areas on the screen until [finder] finds
  /// something, if it doesn't already.
  ///
  /// A list only builds the children that are close to its visible part, so the
  /// others aren't in the widget tree. The areas within another one are
  /// searched each time that scrolling it has built new ones. An area without a
  /// match is scrolled back to where it was.
  static Future<void> _scrollTo(
    WidgetFinder finder, {
    required bool fieldsOnly,
  }) async {
    bool isFound() =>
        finder.find(fieldsOnly: fieldsOnly, includeOffScreen: true).isNotEmpty;

    if (finder.isEmpty || finder.id != null || isFound()) {
      return;
    }
    await _scrollAreas(isFound, searched: Set.identity());
  }

  /// Scrolls through the visible areas that aren't [searched] yet, which are
  /// only the ones within [parent] if it is given, and returns whether
  /// [isFound] became true.
  static Future<bool> _scrollAreas(
    bool Function() isFound, {
    required Set<Element> searched,
    Element? parent,
  }) async {
    for (final info in WidgetFinder(type: 'Scrollable').find()) {
      final element = info.element;
      // A list within another one is gone when that one was scrolled away.
      if (!element.mounted ||
          (parent != null &&
              (searched.length >= _maxSearchedAreas ||
                  !_isWithin(element, parent))) ||
          !searched.add(element)) {
        continue;
      }
      final position =
          ((element as StatefulElement).state as ScrollableState).position;
      // Scrolling through pages would tell the app that they were selected.
      if (!position.hasContentDimensions || position is PageMetrics) {
        continue;
      }
      final start = position.pixels;
      var offset = position.minScrollExtent;
      for (var i = 0; i < _maxScrolledPages && element.mounted; i++) {
        position.jumpTo(min(offset, position.maxScrollExtent));
        await _nextFrame();
        if (isFound() ||
            await _scrollAreas(isFound, searched: searched, parent: element)) {
          return true;
        }
        if (!element.mounted || offset >= position.maxScrollExtent) {
          break;
        }
        offset += position.viewportDimension;
      }
      if (element.mounted) {
        position.jumpTo(start);
        await _nextFrame();
      }
    }
    return false;
  }

  static bool _isWithin(Element element, Element parent) {
    var isWithin = false;
    element.visitAncestorElements((ancestor) {
      isWithin = identical(ancestor, parent);
      return !isWithin;
    });
    return isWithin;
  }

  /// The limit for lists that never end.
  static const _maxScrolledPages = 100;

  /// The limit for lists that never end and have other lists in them.
  static const _maxSearchedAreas = 100;

  /// Taps the visible part of [widget] in its center, and returns that
  /// position.
  static Offset tap(WidgetInfo widget) {
    final WidgetGeometry(:target, :view) = widget.geometry!;
    tapAt(target, viewId: view.viewId);
    return target;
  }

  /// Taps the app at [position], in the same way as a finger on the screen
  /// does, so the tap can also go to the game.
  static void tapAt(Offset position, {int? viewId}) {
    final view = viewId ?? _renderView.flutterView.viewId;
    final pointer = _nextPointer++;
    GestureBinding.instance
      ..handlePointerEvent(
        PointerDownEvent(
          viewId: view,
          pointer: pointer,
          device: pointer,
          position: position,
        ),
      )
      ..handlePointerEvent(
        PointerUpEvent(
          viewId: view,
          pointer: pointer,
          device: pointer,
          position: position,
        ),
      );
  }

  /// The text field that has the focus.
  ///
  /// Throws a [FormatException] if there is none.
  static WidgetInfo focusedField() {
    final focused = WidgetFinder()
        .find(includeOffScreen: true, fieldsOnly: true)
        .where((info) => info.editable!.widget.focusNode.hasFocus)
        .firstOrNull;
    if (focused == null) {
      throw const FormatException(
        'No text field has the focus, pass the label, key, id or index of one.',
      );
    }
    if (focused.isReadOnly) {
      throw FormatException(
        'The widget ${focused.type} (id: ${focused.id}) is read-only.',
      );
    }
    return focused;
  }

  /// Focuses the text [field] and replaces its content with [text], as if it
  /// was typed, so the input formatters are applied and `onChanged` is called.
  ///
  /// With [submit] the action button of the keyboard is pressed afterwards.
  ///
  /// Returns the JSON of the field afterwards, or as it was with the new text
  /// if that made the app remove it, for example to show the next screen.
  static Future<Map<String, Object?>> enterText(
    WidgetInfo field,
    String text, {
    bool submit = false,
  }) async {
    final editable = field.editable!..requestKeyboard();
    // The field can change its selection when it gets the focus.
    await _nextFrame();
    if (!editable.mounted) {
      throw const FormatException('The text field was removed.');
    }
    editable.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      SelectionChangedCause.keyboard,
    );
    final json = field.toJson();
    if (submit) {
      final EditableText(:textInputAction, :maxLines) = editable.widget;
      editable.performAction(
        textInputAction ??
            (maxLines == 1 ? TextInputAction.done : TextInputAction.newline),
      );
    }
    await _nextFrame();
    return field.element.mounted && editable.mounted ? field.toJson() : json;
  }

  /// Renders the last frame of the whole app, including the game, the widgets
  /// around it, dialogs and bottom sheets, to an image with the size of the
  /// app multiplied by [pixelRatio].
  static Future<Image> snapshotApp({double pixelRatio = 1}) {
    final view = _renderView;
    final layer = view.debugLayer;
    if (layer is! OffsetLayer) {
      throw const FormatException('The app has not been rendered yet.');
    }
    // The layer is scaled from logical to physical pixels already.
    final devicePixelRatio = view.configuration.devicePixelRatio;
    return layer.toImage(
      Offset.zero & (view.size * devicePixelRatio),
      // Slightly less than the exact ratio, since the size of the image is
      // rounded up.
      pixelRatio: pixelRatio / devicePixelRatio * (1 - 1e-9),
    );
  }
}
