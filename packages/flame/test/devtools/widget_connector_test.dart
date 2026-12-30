import 'dart:convert';
import 'dart:developer';

import 'package:flame/components.dart';
import 'package:flame/devtools.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/src/devtools/connectors/widget_connector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef _Json = Map<String, dynamic>;

class _Tapper() extends PositionComponent with TapCallbacks {
  this : super(size: Vector2.all(100));

  int taps = 0;

  @override
  void onTapUp(TapUpEvent event) => taps++;
}

/// Calls the service extension [name], and pumps the frames that it waits
/// for.
Future<ServiceExtensionResponse> _call(
  WidgetTester tester,
  String name, [
  Map<String, String> parameters = const {},
]) async {
  final connector = DevToolsService.instance.connectors
      .whereType<WidgetConnector>()
      .single;
  ServiceExtensionResponse? response;
  final future = connector.extensions['ext.flame_devtools.$name']!(parameters)
      .then((value) => response = value);
  for (var i = 0; i < 2000 && response == null; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  return await future;
}

Future<_Json> _result(
  WidgetTester tester,
  String name, [
  Map<String, String> parameters = const {},
]) async {
  final response = await _call(tester, name, parameters);
  expect(response.errorDetail, isNull);
  return json.decode(response.result!) as _Json;
}

Future<String> _error(
  WidgetTester tester,
  String name, [
  Map<String, String> parameters = const {},
]) async {
  final response = await _call(tester, name, parameters);
  expect(response.errorCode, ServiceExtensionResponse.invalidParams);
  return response.errorDetail!;
}

Future<List<_Json>> _widgets(
  WidgetTester tester, [
  Map<String, String> parameters = const {},
]) async {
  final result = await _result(tester, 'getWidgets', parameters);
  return (result['widgets'] as List).cast<_Json>();
}

/// The kind, the type and the text or label of the [widgets].
List<String> _summary(List<_Json> widgets) {
  return widgets.map((widget) {
    final text = widget['text'] ?? widget['label'] ?? '';
    return '${widget['kind']} ${widget['type']} $text';
  }).toList();
}

Future<void> _show(WidgetTester tester, Widget body) {
  return tester.pumpWidget(MaterialApp(home: Scaffold(body: body)));
}

void main() {
  group('getWidgets', () {
    testWidgets('lists the texts, buttons and fields without a game', (
      tester,
    ) async {
      await _show(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Welcome'),
            const TextField(decoration: InputDecoration(labelText: 'Email')),
            const TextField(
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'Password',
                errorText: 'Too short',
              ),
            ),
            FilledButton(
              key: const ValueKey('login'),
              onPressed: () {},
              child: const Text('Log in'),
            ),
            const TextButton(onPressed: null, child: Text('Register')),
            IconButton(
              onPressed: () {},
              tooltip: 'Settings',
              icon: const Icon(Icons.settings),
            ),
            Checkbox(value: true, onChanged: (_) {}),
            Switch(value: false, onChanged: (_) {}),
            GestureDetector(onTap: () {}, child: const Text('Custom')),
          ],
        ),
      );

      final widgets = await _widgets(tester);
      expect(_summary(widgets), [
        'text Text Welcome',
        'field TextField Email',
        'field TextField Password',
        'text Text Too short',
        'button FilledButton Log in',
        'button TextButton Register',
        'button IconButton Settings',
        'button Checkbox ',
        'button Switch ',
        'button GestureDetector Custom',
      ]);

      final welcome = widgets.first;
      final rect = tester.getRect(find.text('Welcome'));
      expect(welcome['position'], [rect.left, rect.top]);
      expect(welcome['size'], [rect.width, rect.height]);
      expect(welcome['visible'], isTrue);
      expect(welcome['hittable'], isTrue);

      final login = widgets[4];
      expect(login['key'], 'login');
      expect(login['enabled'], isTrue);
      expect(login['id'], tester.element(find.byType(FilledButton)).hashCode);
      expect(widgets[5]['enabled'], isFalse);
      expect(widgets[7]['checked'], isTrue);
      expect(widgets[8]['checked'], isFalse);
    });

    testWidgets('names the parts of larger widgets', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DefaultTabController(
            length: 2,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Title'),
                bottom: const TabBar(
                  tabs: [
                    Tab(text: 'One'),
                    Tab(text: 'Two'),
                  ],
                ),
              ),
              body: ListTile(
                title: const Text('Level 1'),
                subtitle: const Text('Easy'),
                onTap: () {},
              ),
              floatingActionButton: FloatingActionButton(
                onPressed: () {},
                child: const Icon(Icons.add, semanticLabel: 'Add'),
              ),
            ),
          ),
        ),
      );

      final widgets = await _widgets(tester);
      expect(
        _summary(widgets),
        unorderedEquals([
          'text Text Title',
          'button InkWell One',
          'button InkWell Two',
          'button ListTile Level 1 Easy',
          'button FloatingActionButton Add',
        ]),
      );
      final one = widgets.singleWhere((widget) => widget['text'] == 'One');
      expect(one['selected'], isTrue);
    });

    testWidgets('lists the texts within a button around other widgets', (
      tester,
    ) async {
      await _show(
        tester,
        GestureDetector(
          onTap: () {},
          child: Column(
            children: [
              const Text('Welcome'),
              TextButton(onPressed: () {}, child: const Text('Next')),
            ],
          ),
        ),
      );

      expect(_summary(await _widgets(tester)), [
        'button GestureDetector ',
        'text Text Welcome',
        'button TextButton Next',
      ]);
    });

    testWidgets('masks the text of an obscured field', (tester) async {
      await _show(
        tester,
        TextField(
          controller: TextEditingController(text: 'secret'),
          obscureText: true,
        ),
      );
      expect((await _widgets(tester)).single['value'], '••••••');
    });

    testWidgets('finds widgets by their text, key and type', (tester) async {
      await _show(
        tester,
        const Column(
          children: [
            Text('Play'),
            Text('Play again'),
            Card(key: ValueKey(1), child: Text('Level 1')),
            Card(key: ValueKey(2), child: Text('Level 2')),
          ],
        ),
      );

      Future<List<String>> find(Map<String, String> parameters) async {
        return _summary(await _widgets(tester, parameters));
      }

      expect(await find({'text': 'play'}), ['text Text Play']);
      expect(await find({'text': 'again'}), ['text Text Play again']);
      expect(await find({'text': 'again', 'exact': 'true'}), isEmpty);
      expect(await find({'key': '2'}), ['widget Card Level 2']);
      expect(await find({'type': 'Card'}), [
        'widget Card Level 1',
        'widget Card Level 2',
      ]);
      expect(await find({'type': 'Card', 'text': 'level 2'}), [
        'widget Card Level 2',
      ]);
      expect(await find({'type': 'Dialog'}), isEmpty);
    });

    testWidgets('leaves out what is not visible', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  Text('Top'),
                  Opacity(opacity: 0, child: Text('Transparent')),
                  Offstage(child: Text('Offstage')),
                  SizedBox(height: 2000),
                  Text('Bottom'),
                ],
              ),
            ),
          ),
        ),
      );

      expect(_summary(await _widgets(tester)), ['text Text Top']);
      final all = await _widgets(tester, {'offScreen': 'true'});
      expect(all.last['text'], 'Bottom');
      expect(all.last['visible'], isFalse);
      expect(all.last['hittable'], isFalse);
    });

    testWidgets('tells which widgets a dialog covers', (tester) async {
      late BuildContext context;
      await _show(
        tester,
        Builder(
          builder: (builderContext) {
            context = builderContext;
            return TextButton(onPressed: () {}, child: const Text('Below'));
          },
        ),
      );
      showDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Sure?'),
          actions: [TextButton(onPressed: () {}, child: const Text('Yes'))],
        ),
      ).ignore();
      await tester.pumpAndSettle();

      final widgets = await _widgets(tester);
      expect(
        {for (final widget in widgets) widget['text']: widget['hittable']},
        {'Below': false, 'Sure?': true, 'Yes': true},
      );
      expect(
        await _error(tester, 'tapWidget', {'text': 'Below'}),
        contains('is in front of it'),
      );
    });

    testWidgets('requires valid parameters', (tester) async {
      await _show(tester, const Text('Hello'));
      expect(
        await _error(tester, 'getWidgets', {'id': 'abc'}),
        'The id has to be a non-negative integer, got abc.',
      );
    });
  });

  group('tapWidget', () {
    testWidgets('taps a widget by its text, key, type, id and index', (
      tester,
    ) async {
      final taps = <String>[];
      await _show(
        tester,
        Column(
          children: [
            for (final name in ['A', 'B'])
              FilledButton(
                key: ValueKey('key$name'),
                onPressed: () => taps.add(name),
                child: Text('Button $name'),
              ),
          ],
        ),
      );

      final result = await _result(tester, 'tapWidget', {'text': 'button b'});
      final center = tester.getCenter(find.byType(FilledButton).last);
      expect(result['position'], [center.dx, center.dy]);
      expect((result['widget'] as _Json)['key'], 'keyB');
      expect(taps, ['B']);

      await _result(tester, 'tapWidget', {'key': 'keyA'});
      await _result(tester, 'tapWidget', {
        'id': '${tester.element(find.byType(FilledButton).last).hashCode}',
      });
      await _result(tester, 'tapWidget', {
        'type': 'FilledButton',
        'index': '0',
      });
      expect(taps, ['B', 'A', 'B', 'A']);

      expect(
        await _error(tester, 'tapWidget', {'type': 'FilledButton'}),
        startsWith(
          'Found 2 widgets with the type FilledButton, choose one of them '
          'with its id or index: FilledButton "Button A" (id: ',
        ),
      );
      expect(
        await _error(tester, 'tapWidget', {
          'type': 'FilledButton',
          'index': '2',
        }),
        contains('at the index 2, 2 were found'),
      );
      expect(
        await _error(tester, 'tapWidget', {'text': 'C'}),
        'No widget with the text "C" was found.',
      );
      expect(await _error(tester, 'tapWidget'), startsWith('Pass a position'));
      expect(taps, hasLength(4));
    });

    testWidgets('does not tap a disabled button', (tester) async {
      await _show(
        tester,
        const FilledButton(onPressed: null, child: Text('Play')),
      );
      expect(
        await _error(tester, 'tapWidget', {'text': 'Play'}),
        endsWith('is disabled.'),
      );
    });

    testWidgets('taps a read-only field, but not a disabled one', (
      tester,
    ) async {
      var taps = 0;
      await _show(
        tester,
        Column(
          children: [
            TextField(
              readOnly: true,
              onTap: () => taps++,
              decoration: const InputDecoration(labelText: 'Birthday'),
            ),
            const TextField(
              enabled: false,
              decoration: InputDecoration(labelText: 'Name'),
            ),
          ],
        ),
      );
      expect(
        [
          for (final widget in await _widgets(tester))
            (widget['label'], widget['enabled'], widget['readOnly']),
        ],
        [
          ('Birthday', true, true),
          ('Name', false, true),
        ],
      );

      await _result(tester, 'tapWidget', {'text': 'Birthday'});
      expect(taps, 1);
      expect(
        await _error(tester, 'tapWidget', {'text': 'Name'}),
        endsWith('is disabled.'),
      );
      expect(
        await _error(tester, 'enterText', {'label': 'Birthday', 'text': 'x'}),
        endsWith('is read-only.'),
      );
    });

    testWidgets('scrolls the widget into view', (tester) async {
      var taps = 0;
      await _show(
        tester,
        SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 2000),
              TextButton(onPressed: () => taps++, child: const Text('Accept')),
            ],
          ),
        ),
      );
      await _result(tester, 'tapWidget', {'text': 'Accept'});
      expect(taps, 1);
    });

    testWidgets('scrolls to a widget that is not built yet', (tester) async {
      final taps = <int>[];
      final controller = ScrollController(initialScrollOffset: 30);
      addTearDown(controller.dispose);
      await _show(
        tester,
        ListView.builder(
          controller: controller,
          itemCount: 100,
          itemBuilder: (_, index) => ListTile(
            title: Text('Level $index'),
            onTap: () => taps.add(index),
          ),
        ),
      );
      expect(await _widgets(tester, {'text': 'Level 90'}), isEmpty);

      expect(
        await _error(tester, 'tapWidget', {'text': 'Level 100'}),
        'No widget with the text "Level 100" was found.',
      );
      expect(controller.offset, 30);

      await _result(tester, 'tapWidget', {'text': 'Level 90'});
      expect(taps, [90]);
    });

    testWidgets('searches lists that are within a list', (tester) async {
      var taps = 0;
      await _show(
        tester,
        ListView(
          children: [
            for (var i = 0; i < 20; i++)
              SizedBox(
                height: 200,
                child: ListView(
                  children: [
                    for (var j = 0; j < 5; j++)
                      ListTile(title: Text('$i-$j'), onTap: () => taps++),
                  ],
                ),
              ),
          ],
        ),
      );
      expect(
        await _error(tester, 'tapWidget', {'text': 'Other'}),
        'No widget with the text "Other" was found.',
      );
      await _result(tester, 'tapWidget', {'text': '19-0'});
      expect(taps, 1);
    });

    testWidgets('scrolls a list that is only built by scrolling', (
      tester,
    ) async {
      String? tapped;
      await _show(
        tester,
        ListView.builder(
          itemCount: 20,
          itemBuilder: (_, i) => SizedBox(
            height: 200,
            child: ListView.builder(
              itemCount: 30,
              itemBuilder: (_, j) => ListTile(
                title: Text('$i-$j'),
                onTap: () => tapped = '$i-$j',
              ),
            ),
          ),
        ),
      );
      await _result(tester, 'tapWidget', {'text': '19-25'});
      expect(tapped, '19-25');
    });

    testWidgets('taps a position in a widget and in the game', (tester) async {
      var taps = 0;
      final tapper = _Tapper();
      final game = FlameGame(children: [tapper]);
      await _show(
        tester,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 100,
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('Menu'),
              ),
            ),
            Expanded(child: GameWidget(game: game)),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();

      final menu = tester.getCenter(find.text('Menu'));
      await _result(tester, 'tapWidget', {
        'x': '${menu.dx}',
        'y': '${menu.dy}',
      });
      expect((taps, tapper.taps), (1, 0));

      await _result(tester, 'tapWidget', {'x': '50', 'y': '150'});
      await tester.pump(const Duration(seconds: 1));
      expect((taps, tapper.taps), (1, 1));

      expect(
        await _error(tester, 'tapWidget', {'x': '1'}),
        contains('have to be numbers'),
      );
    });
  });

  group('enterText', () {
    testWidgets('fills in a field by its label, key and index', (tester) async {
      final changes = <String>[];
      final submitted = <String>[];
      await _show(
        tester,
        Column(
          children: [
            const Text('Email'),
            TextFormField(
              decoration: const InputDecoration(labelText: 'Email address'),
              onChanged: changes.add,
            ),
            TextField(
              key: const ValueKey('age'),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: submitted.add,
            ),
          ],
        ),
      );

      final result = await _result(tester, 'enterText', {
        'label': 'email',
        'text': 'a@b.c',
      });
      final field = result['widget'] as _Json;
      expect(field['value'], 'a@b.c');
      expect(field['focused'], isTrue);
      expect(changes, ['a@b.c']);

      // Without a target the focused field is used.
      await _result(tester, 'enterText', {'text': 'd@e.f'});
      expect(changes, ['a@b.c', 'd@e.f']);

      await _result(tester, 'enterText', {
        'key': 'age',
        'text': '4x2',
        'submit': 'true',
      });
      expect(submitted, ['42']);

      await _result(tester, 'enterText', {
        'currentText': 'Email',
        'text': 'g@h.i',
      });
      expect((await _widgets(tester, {'text': 'g@h.i'})).length, 1);

      await _result(tester, 'enterText', {'index': '0', 'text': ''});
      expect(changes.last, '');

      expect(
        await _error(tester, 'enterText', {'label': 'Name', 'text': ''}),
        'No text field with the label "Name" was found.',
      );
      expect(await _error(tester, 'enterText'), 'Missing text parameter.');
    });

    testWidgets('succeeds when the field is gone afterwards', (tester) async {
      for (final submit in [true, false]) {
        final isDone = ValueNotifier(false);
        addTearDown(isDone.dispose);
        await _show(
          tester,
          ValueListenableBuilder(
            valueListenable: isDone,
            builder: (_, value, _) => value
                ? const Text('Welcome')
                : TextField(
                    key: const ValueKey('code'),
                    onChanged: submit ? null : (_) => isDone.value = true,
                    onSubmitted: (_) => isDone.value = true,
                  ),
          ),
        );

        final result = await _result(tester, 'enterText', {
          'key': 'code',
          'text': '1234',
          'submit': '$submit',
        });
        final field = result['widget'] as _Json;
        expect(field['key'], 'code');
        expect(field['value'], '1234');
        expect((await _widgets(tester)).single['text'], 'Welcome');
      }
    });

    testWidgets('needs a focused or an editable field', (tester) async {
      await _show(
        tester,
        const TextField(
          enabled: false,
          decoration: InputDecoration(labelText: 'Name'),
        ),
      );
      expect(
        await _error(tester, 'enterText', {'text': 'x'}),
        startsWith('No text field has the focus'),
      );
      expect((await _widgets(tester)).single['enabled'], isFalse);
      await _error(tester, 'enterText', {'text': 'x', 'label': 'Name'});
    });
  });

  testWidgets('snapshotApp renders the widgets on top of the game', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(200, 100)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            GameWidget(game: FlameGame()),
            const Positioned(
              left: 50,
              top: 0,
              width: 50,
              height: 50,
              child: ColoredBox(color: Color(0xFFFF0000)),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    await tester.runAsync(() async {
      final image = await WidgetConnector.snapshotApp();
      expect((image.width, image.height), (100, 50));
      final bytes = (await image.toByteData())!;
      int pixel(int x, int y) => bytes.getUint32((y * 100 + x) * 4);
      expect(pixel(10, 10), 0x000000FF);
      expect(pixel(75, 25), 0xFF0000FF);
      image.dispose();
    });
  });
}
