import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:stage_contract/stage_contract.dart' show GestureType;
import 'package:yelahze_app/src/gestures.dart';

const start = Offset(100, 100);

Gesture? one(List<Offset> path) {
  final g = GestureInterpreter()..down(1, path.first);
  for (final p in path.skip(1)) {
    g.move(1, p);
  }
  return g.up(1, path.last);
}

Gesture? pair({double angle = 0, double ratio = 1}) {
  final g = GestureInterpreter()
    ..down(1, start)
    ..down(2, start + const Offset(100, 0));
  for (var i = 1; i <= 10; i++) {
    final a = angle * i / 10;
    final length = 100 * (1 + (ratio - 1) * i / 10);
    g.move(2, start + Offset(math.cos(a), math.sin(a)) * length);
  }
  final a = Offset(math.cos(angle), math.sin(angle)) * (100 * ratio);
  final result = g.up(2, start + a);
  expect(g.up(1, start), isNull, reason: 'the second lift adds nothing');
  return result;
}

void main() {
  test('small movement is a tap at the down point', () {
    final g = one([start, start + const Offset(tapSlop, 0)])!;
    expect((g.type, g.at), (GestureType.tap, start));
  });

  test('larger movement is a drag with a drop point', () {
    final end = start + const Offset(60, 40);
    final g = one([start, end])!;
    expect((g.type, g.at, g.drop), (GestureType.drag, start, end));
  });

  test('dragging away and back does nothing', () {
    expect(one([start, start + const Offset(80, 0), start]), isNull);
  });

  test('two fingers: turn, pinch, spread and small wobbles', () {
    expect(pair(angle: math.pi / 2)!.type, GestureType.rotate);
    expect(pair(angle: -math.pi / 4)!.type, GestureType.rotate);
    expect(pair(ratio: 1.6)!.type, GestureType.scale);
    expect(pair(ratio: .6)!.type, GestureType.scale);
    expect(pair(angle: math.pi / 12, ratio: 1.1), isNull);
    expect(pair(), isNull);
  });

  test('a turn across the half circle is measured the short way', () {
    final g = GestureInterpreter()
      ..down(1, start)
      ..down(2, start + const Offset(-100, 5));
    g.move(2, start + const Offset(-100, -5));
    expect(g.up(2, start + const Offset(-100, -5)), isNull);
  });

  test('a third finger or a cancel drops the whole gesture', () {
    final g = GestureInterpreter()
      ..down(1, start)
      ..down(2, start + const Offset(50, 0))
      ..down(3, start + const Offset(0, 50));
    expect(g.up(3, start), isNull);
    expect(g.up(2, start), isNull);
    expect(g.up(1, start), isNull);
    g.down(4, start);
    expect(g.up(4, start)!.type, GestureType.tap);
    g.down(5, start);
    g.cancel(5);
    expect(g.up(5, start), isNull);
  });

  test('after one of two fingers lifts, the other cannot start a tap', () {
    final g = GestureInterpreter()
      ..down(1, start)
      ..down(2, start + const Offset(50, 0));
    g.up(1, start);
    g.down(3, start);
    expect(g.up(3, start), isNull);
    expect(g.up(2, start), isNull);
  });

  test('handles need a real turn or pull, and name their object', () {
    Gesture? use(GestureType type, Offset to) {
      final g = GestureInterpreter()
        ..down(
          1,
          start,
          handle: ScreenHandle(
            object: 'x',
            gesture: type,
            area: Rect.fromCircle(center: start, radius: 24),
            pivot: start - const Offset(50, 0),
          ),
        );
      return g.up(1, to);
    }

    expect(use(GestureType.rotate, start), isNull);
    expect(use(GestureType.rotate, start + const Offset(0, 10)), isNull);
    final turned = use(GestureType.rotate, start + const Offset(-20, 45))!;
    expect((turned.type, turned.object), (GestureType.rotate, 'x'));
    expect(use(GestureType.scale, start + const Offset(20, 0)), isNull);
    expect(
      use(GestureType.scale, start + const Offset(30, 0))!.type,
      GestureType.scale,
    );
  });
}
