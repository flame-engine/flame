import 'package:flame/events.dart';
import 'package:flame/extensions.dart';
import 'package:flutter/gestures.dart';

class DragUpdateEvent(
  final int pointerId,
  super.game,
  DragUpdateDetails details,
) extends DisplacementEvent<DragUpdateDetails> {
  // `globalPosition` is where the pointer is after the move, so the move
  // started `delta` before it.
  this
    : super(
        raw: details,
        deviceStartPosition:
            details.globalPosition.toVector2() - details.delta.toVector2(),
        deviceEndPosition: details.globalPosition.toVector2(),
      );

  final Duration timestamp = details.sourceTimeStamp ?? Duration.zero;

  @override
  String toString() =>
      'DragUpdateEvent('
      'pointerId: $pointerId, '
      'deviceStartPosition: $deviceStartPosition, '
      'deviceEndPosition: $deviceEndPosition, '
      'canvasStartPosition: $canvasStartPosition, '
      'canvasEndPosition: $canvasEndPosition, '
      'canvasDelta: $canvasDelta, '
      'timestamp: $timestamp'
      ')';
}
