// A handle must never take a touch that belongs to another object in play.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stage_contract/stage_contract.dart';
import 'package:yelahze_app/src/handles.dart';

import 'support.dart';

/// A rotatable square in the middle with a tappable neighbour on each side
/// named in [neighbours].
Stage crowded(List<(double, double)> neighbours) {
  Map<String, Object> object(String id, double x, double y) => {
    'id': id,
    'layer': 1,
    'rect': {'x': x, 'y': y, 'w': 0.2, 'h': 0.16},
    'initial': 'a',
    'states': {
      for (final s in ['a', 'b']) s: {'sprite': 'square', 'label': '$id $s'},
    },
  };
  Map<String, Object> action(String object, String gesture) => {
    'id': '$gesture-$object',
    'gesture': gesture,
    'object': object,
    'label': '$gesture $object',
    'set': {object: 'b'},
  };
  return parseStage(<String, Object?>{
    'schemaVersion': 1,
    'id': 'crowded',
    'chapter': 'demo',
    'order': 1,
    'mechanic': 'gestures',
    'title': 'شلوغ',
    'prompt': 'بچرخان.',
    'objects': <Object?>[
      object('middle', 0.4, 0.42),
      for (final (i, (x, y)) in neighbours.indexed) object('n$i', x, y),
    ],
    'actions': <Object?>[
      action('middle', 'rotate'),
      for (var i = 0; i < neighbours.length; i++) action('n$i', 'tap'),
    ],
    'win': {'object': 'middle', 'state': 'b'},
    'hints': ['یک', 'دو'],
    'why': 'آزمایش.',
    'joke': 'تمام.',
    'solution': ['rotate-middle'],
  });
}

const sizes = [Size(280, 350), Size(320, 400), Size(360, 450), Size(600, 750)];

/// Just outside each corner of the middle square.
const bottomLeft = (0.2, 0.58);
const allCorners = [bottomLeft, (0.6, 0.58), (0.2, 0.26), (0.6, 0.26)];

void main() {
  test('handles never overlap another object in play, at any scene size', () {
    final stages = [
      ...demoStages(),
      crowded([bottomLeft]),
      crowded(allCorners.sublist(0, 3)),
    ];
    var checked = 0;
    for (final s in stages) {
      for (final w in reachableWorlds(s)) {
        final inPlay = {
          for (final a in availableActions(s, w)) ...[a.object, ?a.target],
        };
        for (final size in sizes) {
          for (final h in placeHandles(s, w, size)) {
            checked++;
            for (final id in inPlay.where((id) => id != h.object)) {
              final other = pixelRect(stateOf(s, w, id).rect, size);
              expect(
                other.deflate(.01).overlaps(h.area),
                isFalse,
                reason: '${s.id}: ${h.object} handle over $id at $size',
              );
            }
          }
        }
      }
    }
    expect(checked, greaterThan(0));
  });

  testWidgets(
    'a blocked corner moves the handle and the neighbour still taps',
    (tester) async {
      useScreen(tester, const Size(360, 780));
      final s = crowded([bottomLeft]);
      await pumpGame(tester, s);
      final handle = tester.getCenter(
        find.byKey(const ValueKey('handle-middle-rotate')),
      );
      final middle = tester.getCenter(
        find.byKey(const ValueKey('object-middle')),
      );
      expect(handle.dx, greaterThan(middle.dx));
      final at = touchPoint(s, s.initialWorld, 'n0')!;
      await tester.tapAt(onScene(tester, at));
      await tester.pump();
      expect(worldOf(tester)['n0'], 'b');
    },
  );

  testWidgets('with no free corner there is no handle but two fingers work', (
    tester,
  ) async {
    useScreen(tester, const Size(360, 780));
    final s = crowded(allCorners);
    await pumpGame(tester, s);
    expect(find.byKey(const ValueKey('handle-middle-rotate')), findsNothing);
    final at = touchPoint(s, s.initialWorld, 'middle')!;
    await twoFingers(tester, onScene(tester, at), angle: 1.6);
    expect(worldOf(tester)['middle'], 'b');
    expect(validateStage(s), isNotEmpty);
  });

  testWidgets('two handles on one object leave the object its own touch', (
    tester,
  ) async {
    useScreen(tester, const Size(360, 780));
    final s = twoHandles();
    expect(validateStage(s), isEmpty);
    final w = s.initialWorld;
    await pumpGame(tester, s);
    final rotate = tester.getRect(
      find.byKey(const ValueKey('handle-middle-rotate')),
    );
    final scale = tester.getRect(
      find.byKey(const ValueKey('handle-middle-scale')),
    );
    expect(rotate.overlaps(scale), isFalse);
    for (final a in availableActions(s, w)) {
      await pumpGame(tester, s);
      switch (a.gesture) {
        case GestureType.tap:
          final at = touchPoint(s, w, a.object)!;
          await tester.tapAt(onScene(tester, at));
          await tester.pump();
        case GestureType.rotate || GestureType.scale:
          await useHandle(tester, a);
        case GestureType.drag:
          fail('no drag here');
      }
      expect(worldOf(tester), perform(s, w, a), reason: a.id);
    }
  });
}

/// One object that can be tapped, turned and resized, and a neighbour.
Stage twoHandles() {
  Map<String, Object> object(String id, double x) => {
    'id': id,
    'layer': 1,
    'rect': {'x': x, 'y': 0.4, 'w': 0.3, 'h': 0.24},
    'initial': 'a',
    'states': {
      for (final s in ['a', 'b', 'c', 'd'])
        s: {'sprite': 'square', 'label': '$id $s'},
    },
  };
  Map<String, Object> action(String object, String gesture, String to) => {
    'id': '$gesture-$object',
    'gesture': gesture,
    'object': object,
    'label': '$gesture $object',
    'set': {object: to},
  };
  return parseStage(<String, Object?>{
    'schemaVersion': 1,
    'id': 'two-handles',
    'chapter': 'demo',
    'order': 1,
    'mechanic': 'gestures',
    'title': 'دو دستگیره',
    'prompt': 'بچرخان.',
    'objects': <Object?>[object('middle', 0.3), object('side', 0.68)],
    'actions': <Object?>[
      action('middle', 'rotate', 'b'),
      action('middle', 'scale', 'c'),
      action('middle', 'tap', 'd'),
      action('side', 'tap', 'b'),
    ],
    'win': {'object': 'middle', 'state': 'b'},
    'hints': ['یک', 'دو'],
    'why': 'آزمایش.',
    'joke': 'تمام.',
    'solution': ['rotate-middle'],
  });
}
