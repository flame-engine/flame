import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flame_audio/bgm.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockAudioPlayer() extends Mock implements AudioPlayer;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(AssetSource(''));
    registerFallbackValue(ReleaseMode.loop);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(name),
        (_) async => null,
      );
    }
  });

  group('Bgm', () {
    late _MockAudioPlayer player;
    late Bgm bgm;
    late List<Completer<void>> pendingSources;
    // The source that finished loading last, which is the one the player holds.
    String? loadedSource;

    setUp(() {
      player = _MockAudioPlayer();
      pendingSources = [];
      loadedSource = null;
      when(() => player.release()).thenAnswer((_) async {});
      when(() => player.setReleaseMode(any())).thenAnswer((_) async {});
      when(() => player.setVolume(any())).thenAnswer((_) async {});
      when(() => player.setSource(any())).thenAnswer((invocation) async {
        final source = invocation.positionalArguments.single as AssetSource;
        final completer = Completer<void>();
        pendingSources.add(completer);
        await completer.future;
        loadedSource = source.path;
      });
      when(() => player.resume()).thenAnswer((_) async {});
      when(() => player.pause()).thenAnswer((_) async {});
      when(() => player.stop()).thenAnswer((_) async {});
      // A player that has just loaded a source but not started it is stopped.
      when(() => player.state).thenReturn(PlayerState.stopped);
      bgm = Bgm()..audioPlayer = player;
    });

    Future<void> untilSourceIsLoading(int count) async {
      while (pendingSources.length < count) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('stop while play is still loading keeps the music stopped', () async {
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);

      await bgm.stop();
      pendingSources.single.complete();
      await playing;

      verifyNever(() => player.resume());
      expect(bgm.isPlaying, isFalse);
    });

    test('play after stop starts the music', () async {
      await bgm.stop();
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      pendingSources.single.complete();
      await playing;

      verify(() => player.resume()).called(1);
      expect(bgm.isPlaying, isTrue);
    });

    test('stop while the music is starting leaves isPlaying false', () async {
      final resuming = Completer<void>();
      when(() => player.resume()).thenAnswer((_) => resuming.future);
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      pendingSources.single.complete();
      await Future<void>.delayed(Duration.zero);

      await bgm.stop();
      resuming.complete();
      await playing;

      verify(() => player.stop()).called(1);
      expect(bgm.isPlaying, isFalse);
    });

    test(
      'play while another play is loading starts only the last one',
      () async {
        final first = bgm.play('first.mp3');
        await pumpEventQueue();
        final second = bgm.play('second.mp3');
        await pumpEventQueue();

        // Finish whatever is loading, newest first, so that the older track is
        // the last to load whenever the two load at the same time.
        while (pendingSources.isNotEmpty) {
          pendingSources.removeLast().complete();
          await pumpEventQueue();
        }
        await Future.wait([first, second]);

        expect(loadedSource, 'second.mp3');
        verify(() => player.resume()).called(1);
        expect(bgm.isPlaying, isTrue);
      },
    );

    test('play replaced while it waits loads nothing', () async {
      final first = bgm.play('first.mp3');
      await untilSourceIsLoading(1);
      final second = bgm.play('second.mp3');
      final third = bgm.play('third.mp3');

      pendingSources[0].complete();
      await untilSourceIsLoading(2);
      pendingSources[1].complete();
      await Future.wait([first, second, third]);

      expect(loadedSource, 'third.mp3');
      verify(() => player.release()).called(2);
      verify(() => player.setSource(any())).called(2);
    });

    test('stop while a play is waiting keeps it from loading', () async {
      final first = bgm.play('first.mp3');
      await untilSourceIsLoading(1);
      final second = bgm.play('second.mp3');

      await bgm.stop();
      pendingSources.single.complete();
      await Future.wait([first, second]);

      verify(() => player.setSource(any())).called(1);
      verifyNever(() => player.resume());
      expect(bgm.isPlaying, isFalse);
    });

    test('dispose while a play is waiting keeps it off the player', () async {
      when(() => player.dispose()).thenAnswer((_) async {});
      final first = bgm.play('first.mp3');
      await untilSourceIsLoading(1);
      final second = bgm.play('second.mp3');

      await bgm.dispose();
      pendingSources.single.complete();
      await Future.wait([first, second]);

      verify(() => player.release()).called(1);
      verifyNever(() => player.resume());
    });

    test('play whose load fails does not block the next one', () async {
      final first = bgm.play('first.mp3');
      final firstFailed = expectLater(first, throwsException);
      await untilSourceIsLoading(1);
      final second = bgm.play('second.mp3');

      pendingSources[0].completeError(Exception('load failed'));
      await untilSourceIsLoading(2);
      pendingSources[1].complete();
      await second;
      await firstFailed;

      expect(loadedSource, 'second.mp3');
      expect(bgm.isPlaying, isTrue);
    });

    test('play whose resume fails leaves isPlaying false', () async {
      when(() => player.resume()).thenThrow(Exception('resume failed'));
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      pendingSources.single.complete();

      await expectLater(playing, throwsException);
      expect(bgm.isPlaying, isFalse);
    });

    test('pause while play is still loading keeps the music paused', () async {
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);

      await bgm.pause();
      pendingSources.single.complete();
      await playing;

      verifyNever(() => player.resume());
      expect(bgm.isPlaying, isFalse);
    });

    test('resume after a pause during loading starts the track', () async {
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      await bgm.pause();
      pendingSources.single.complete();
      await playing;

      await bgm.resume();

      verify(() => player.resume()).called(1);
      expect(bgm.isPlaying, isTrue);
    });

    test('pause and resume while play is loading start the track', () async {
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      await bgm.pause();
      await bgm.resume();
      clearInteractions(player);

      pendingSources.single.complete();
      await playing;

      verify(() => player.resume()).called(1);
      expect(bgm.isPlaying, isTrue);
    });

    test('play after pause starts the music', () async {
      await bgm.pause();
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      pendingSources.single.complete();
      await playing;

      verify(() => player.resume()).called(1);
      expect(bgm.isPlaying, isTrue);
    });

    test(
      'app in the background while play is loading starts the track only '
      'when the app is resumed',
      () async {
        final playing = bgm.play('song.mp3');
        await untilSourceIsLoading(1);

        bgm.didChangeAppLifecycleState(AppLifecycleState.paused);
        pendingSources.single.complete();
        await playing;

        verifyNever(() => player.resume());
        expect(bgm.isPlaying, isTrue);

        bgm.didChangeAppLifecycleState(AppLifecycleState.resumed);

        verify(() => player.resume()).called(1);
      },
    );

    test(
      'play called while the app is in the background waits for it',
      () async {
        bgm.didChangeAppLifecycleState(AppLifecycleState.hidden);
        final playing = bgm.play('song.mp3');
        await untilSourceIsLoading(1);
        pendingSources.single.complete();
        await playing;

        verifyNever(() => player.resume());

        bgm.didChangeAppLifecycleState(AppLifecycleState.resumed);

        verify(() => player.resume()).called(1);
      },
    );

    test('app back before play has loaded starts the track', () async {
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      bgm.didChangeAppLifecycleState(AppLifecycleState.inactive);
      bgm.didChangeAppLifecycleState(AppLifecycleState.resumed);

      pendingSources.single.complete();
      await playing;

      verify(() => player.resume()).called(1);
      expect(bgm.isPlaying, isTrue);
    });

    test('app resumed after pause keeps the music paused', () async {
      final playing = bgm.play('song.mp3');
      await untilSourceIsLoading(1);
      pendingSources.single.complete();
      await playing;
      await bgm.pause();
      when(() => player.state).thenReturn(PlayerState.paused);
      clearInteractions(player);

      bgm.didChangeAppLifecycleState(AppLifecycleState.paused);
      bgm.didChangeAppLifecycleState(AppLifecycleState.resumed);

      verifyNever(() => player.resume());
    });
  });
}
