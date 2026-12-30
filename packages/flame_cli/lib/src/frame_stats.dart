import 'package:vm_service/vm_service.dart' show Event;

/// How long the phases of a single frame took, as Flutter reports it to the
/// Dart VM Service for every frame that it has drawn.
class const FrameTiming({
  /// When the frame started to build, on the monotonic clock of the engine.
  required final Duration start,

  /// The time from the vsync signal until the frame was rasterized.
  required final Duration total,
  required final Duration build,
  required final Duration raster,
}) {
  /// The timing that [event] reports, or null if it is an event of another
  /// kind.
  static FrameTiming? tryParse(Event event) {
    if (event.extensionKind != 'Flutter.Frame') {
      return null;
    }
    final data = event.extensionData!.data;
    Duration read(String key) => Duration(microseconds: data[key] as int);
    return FrameTiming(
      start: read('startTime'),
      total: read('elapsed'),
      build: read('build'),
      raster: read('raster'),
    );
  }
}

/// The average and the worst of a number of durations, in milliseconds.
class const TimeStats({
  required final double average,
  required final double worst,
}) {
  factory TimeStats.of(Iterable<Duration> durations) {
    final times = [
      for (final duration in durations)
        duration.inMicroseconds / Duration.microsecondsPerMillisecond,
    ];
    return TimeStats(
      average: times.reduce((a, b) => a + b) / times.length,
      worst: times.reduce((a, b) => a > b ? a : b),
    );
  }

  Map<String, Object> toJson() => {'average': average, 'worst': worst};

  @override
  String toString() {
    return '${average.toStringAsFixed(1)} ms average, '
        '${worst.toStringAsFixed(1)} ms worst';
  }
}

/// How fast the app drew its frames while it was measured.
class const FrameStats({
  required final int count,

  /// The number of frames per second, or null when it can't be told because
  /// fewer than two frames were drawn.
  required final double? fps,
  required final TimeStats total,
  required final TimeStats build,
  required final TimeStats raster,
}) {
  /// The stats of the [timings], or null if there are none, which is the case
  /// when nothing changes on the screen.
  static FrameStats? of(List<FrameTiming> timings) {
    if (timings.isEmpty) {
      return null;
    }
    final span = timings.last.start - timings.first.start;
    return FrameStats(
      count: timings.length,
      fps: span > Duration.zero
          ? (timings.length - 1) *
                Duration.microsecondsPerSecond /
                span.inMicroseconds
          : null,
      total: TimeStats.of(timings.map((timing) => timing.total)),
      build: TimeStats.of(timings.map((timing) => timing.build)),
      raster: TimeStats.of(timings.map((timing) => timing.raster)),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'count': count,
      'fps': fps,
      'totalTime': total.toJson(),
      'buildTime': build.toJson(),
      'rasterTime': raster.toJson(),
    };
  }
}
