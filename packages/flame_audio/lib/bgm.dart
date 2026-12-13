import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:synchronized/synchronized.dart';

/// {@template _bgm}
/// The looping background music class.
///
/// This class helps with looping background music management that reacts to
/// application lifecycle state changes. On construction, the instance is added
/// as an observer to the [WidgetsBinding] instance. A [dispose] function is
/// provided in case this functionality needs to be unloaded but the app needs
/// to keep running.
/// {@endtemplate}
class Bgm({AudioCache? audioCache}) extends WidgetsBindingObserver {
  /// {@macro _bgm}
  this;

  bool _isRegistered = false;

  /// The [AudioPlayer] instance that is used to play the audio.
  AudioPlayer audioPlayer = AudioPlayer()
    ..audioCache = audioCache ?? AudioCache.instance;

  /// Whether [Bgm] is playing or not.
  bool isPlaying = false;

  /// Counts the calls to [play] and [stop], so that a [play] that is still
  /// loading knows when it has been replaced or stopped.
  int _playId = 0;

  /// Lets one [play] at a time load its track into the [audioPlayer], so that
  /// a track that loads late cannot replace a newer one.
  final Lock _loadLock = Lock();

  /// Whether [pause] was called after the last [play] or [resume], so that a
  /// [play] that is still loading does not start the track.
  bool _isPaused = false;

  /// Whether the app has left the resumed state, so that a [play] that
  /// finishes loading leaves the track for [didChangeAppLifecycleState] to
  /// start when the app is resumed.
  bool _isAutoPaused = false;

  /// Registers a [WidgetsBinding] observer.
  ///
  /// This must be called for auto-pause and resume to work properly.
  Future<void> initialize({AudioContext? audioContext}) async {
    if (_isRegistered) {
      return;
    }
    _isRegistered = true;

    // Avoid requesting audio focus
    audioContext ??= AudioContextConfig(
      focus: AudioContextConfigFocus.mixWithOthers,
    ).build();
    await audioPlayer.setAudioContext(audioContext);

    WidgetsBinding.instance.addObserver(this);
  }

  /// Dispose the [WidgetsBinding] observer.
  Future<void> dispose() async {
    _playId++;
    await audioPlayer.dispose();
    if (!_isRegistered) {
      return;
    }
    WidgetsBinding.instance.removeObserver(this);
    _isRegistered = false;
  }

  /// Plays and loops a background music file specified by [fileName].
  ///
  /// The [fileName] is the full path of the asset, as declared in the
  /// `pubspec.yaml`, for example `assets/audio/song.mp3`.
  ///
  /// The volume can be specified in the optional named parameter [volume]
  /// where `0` means off and `1` means max.
  ///
  /// It is safe to call this function even when a current BGM track is
  /// playing. If [stop] or [play] is called before the track has loaded, this
  /// track does not start. Tracks load one at a time, so a new track starts to
  /// load once the one before it has finished loading.
  ///
  /// If [pause] is called before the track has loaded, the track loads but
  /// only starts on [resume]. If the app is in the background when the track
  /// has loaded, it starts when the app is resumed.
  Future<void> play(
    String fileName, {
    double volume = 1,
    String? package,
  }) async {
    final playId = ++_playId;
    _isPaused = false;
    await _loadLock.synchronized(() async {
      if (playId != _playId) {
        return;
      }
      await audioPlayer.release();
      await audioPlayer.setReleaseMode(ReleaseMode.loop);
      await audioPlayer.setVolume(volume);
      final path = package == null ? fileName : 'packages/$package/$fileName';
      await audioPlayer.setSource(AssetSource(path));
    });
    if (playId != _playId || _isPaused) {
      return;
    }
    isPlaying = true;
    if (_isAutoPaused) {
      return;
    }
    try {
      await audioPlayer.resume();
    } catch (_) {
      if (playId == _playId) {
        isPlaying = false;
      }
      rethrow;
    }
  }

  /// Stops the currently playing background music track (if any), including
  /// one that [play] is still loading.
  Future<void> stop() async {
    _playId++;
    isPlaying = false;
    await audioPlayer.stop();
  }

  /// Resumes the currently played (but resumed) background music.
  Future<void> resume() async {
    _isPaused = false;
    isPlaying = true;
    await audioPlayer.resume();
  }

  /// Pauses the background music without unloading or resetting the audio
  /// player, including a track that [play] is still loading.
  Future<void> pause() async {
    _isPaused = true;
    isPlaying = false;
    await audioPlayer.pause();
  }

  /// Handler for AppLifecycleState changes.
  ///
  /// This function handles the automatic pause and resume when the app
  /// lifecycle state changes. There is NO NEED to call this function directly
  /// directly.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAutoPaused = state != AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      // A track that finished loading while the app was in the background was
      // never started, and its player is stopped if the app left the resumed
      // state before play released the player.
      final playerState = audioPlayer.state;
      if (isPlaying &&
          (playerState == PlayerState.paused ||
              playerState == PlayerState.stopped)) {
        audioPlayer.resume();
      }
    } else {
      audioPlayer.pause();
    }
  }
}
