import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs before every test file: answers the calls of the Yaru title bars
/// to the window, which has no plugin in tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
    ..setMockMethodCallHandler(
      const MethodChannel('yaru_window'),
      (call) async => call.method == 'state' ? _windowState : null,
    )
    // Listening to the window events sends no event.
    ..setMockMethodCallHandler(
      const MethodChannel('yaru_window/events'),
      (_) async => null,
    );
  await testMain();
}

const _windowState = <String, Object?>{
  'active': true,
  'closable': true,
  'maximizable': true,
  'minimizable': true,
  'movable': true,
  'title': 'Flame Studio',
};
