// Real touches, the accessible list, the screen reader and the solver must all
// allow the same moves, in every reachable world of the synthetic pack.
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stage_contract/stage_contract.dart';

import 'support.dart';

const screens = {'360x780': Size(360, 780), '320x568': Size(320, 568)};

void main() {
  for (final stage in demoStages()) {
    for (final MapEntry(key: name, value: size) in screens.entries) {
      testWidgets('${stage.id} $name: every available action by real touch', (
        tester,
      ) async {
        useScreen(tester, size);
        for (final w in reachableWorlds(stage)) {
          for (final a in availableActions(stage, w)) {
            final expected = perform(stage, w, a);
            Future<void> check(Future<void> Function() act) async {
              await pumpGame(tester, stage, world: w);
              await act();
              expect(worldOf(tester), expected, reason: '${a.id} from $w');
              if (a.feedback case final text?) {
                expect(find.text(text), findsOneWidget);
              }
            }

            final at = touchPoint(stage, w, a.object)!;
            switch (a.gesture) {
              case GestureType.tap:
                await check(() async {
                  await tester.tapAt(onScene(tester, at));
                  await tester.pump();
                });
              case GestureType.drag:
                final to = touchPoint(stage, w, a.target!, dragging: a.object)!;
                await check(
                  () => drag(tester, onScene(tester, at), onScene(tester, to)),
                );
              case GestureType.rotate:
                await check(() => useHandle(tester, a));
                await check(
                  () => twoFingers(
                    tester,
                    onScene(tester, at),
                    angle: math.pi / 2,
                  ),
                );
              case GestureType.scale:
                await check(() => useHandle(tester, a));
                for (final ratio in [1.8, 0.5]) {
                  await check(
                    () => twoFingers(tester, onScene(tester, at), ratio: ratio),
                  );
                }
            }
          }
        }
      });
    }

    testWidgets('${stage.id}: touches allow nothing beyond the rules', (
      tester,
    ) async {
      useScreen(tester, screens['360x780']!);
      for (final w in reachableWorlds(stage)) {
        final visible = [
          for (final id in stage.objects.keys)
            if (touchPoint(stage, w, id) case final p?)
              if (!stateOf(stage, w, id).hidden) (id, p),
        ];
        Future<void> check(
          StageAction? resolved,
          Future<void> Function() act,
          String what,
        ) async {
          await pumpGame(tester, stage, world: w);
          await act();
          expect(
            worldOf(tester),
            resolved == null ? w : perform(stage, w, resolved),
            reason: '$what from $w',
          );
        }

        for (final (id, p) in visible) {
          await check(resolveTouch(stage, w, GestureType.tap, p), () async {
            await tester.tapAt(onScene(tester, p));
            await tester.pump();
          }, 'tap $id');
          await check(
            resolveTouch(stage, w, GestureType.rotate, p),
            () => twoFingers(tester, onScene(tester, p), angle: math.pi / 2),
            'rotate $id',
          );
          await check(
            resolveTouch(stage, w, GestureType.scale, p),
            () => twoFingers(tester, onScene(tester, p), ratio: 1.8),
            'pinch $id',
          );
          for (final other in stage.objects.keys) {
            if (other == id || stateOf(stage, w, other).hidden) continue;
            final to = touchPoint(stage, w, other, dragging: id);
            if (to == null) continue;
            await check(
              resolveTouch(stage, w, GestureType.drag, p, drop: to),
              () => drag(tester, onScene(tester, p), onScene(tester, to)),
              'drag $id to $other',
            );
          }
        }
      }
    });

    testWidgets('${stage.id}: the action list matches the rules', (
      tester,
    ) async {
      useScreen(tester, screens['360x780']!);
      for (final w in reachableWorlds(stage)) {
        final actions = availableActions(stage, w);
        if (actions.isEmpty) continue;
        for (final a in actions) {
          await pumpGame(tester, stage, world: w);
          await tester.tap(find.text('کارها'));
          await tester.pumpAndSettle();
          expect(
            tester
                .widgetList<ListTile>(find.byType(ListTile))
                .map((t) => (t.key! as ValueKey<String>).value),
            [for (final x in actions) 'action-${x.id}'],
          );
          await tester.tap(find.byKey(ValueKey('action-${a.id}')));
          await tester.pumpAndSettle();
          expect(worldOf(tester), perform(stage, w, a));
        }
      }
    });

    testWidgets('${stage.id}: the solver path wins by touch', (tester) async {
      useScreen(tester, screens['360x780']!);
      await pumpGame(tester, stage);
      final path = solve(stage).shortest!;
      for (final id in path) {
        final a = stage.actions.firstWhere((x) => x.id == id);
        final w = worldOf(tester);
        final at = onScene(tester, touchPoint(stage, w, a.object)!);
        switch (a.gesture) {
          case GestureType.tap:
            await tester.tapAt(at);
            await tester.pump();
          case GestureType.drag:
            final to = touchPoint(stage, w, a.target!, dragging: a.object)!;
            await drag(tester, at, onScene(tester, to));
          case GestureType.rotate || GestureType.scale:
            await useHandle(tester, a);
        }
      }
      expect(isWon(stage, worldOf(tester)), isTrue);
      expect(find.text('★★★'), findsOneWidget);
      expect(find.text('کارها'), findsNothing);
    });

    testWidgets('${stage.id}: screen reader taps follow the rules', (
      tester,
    ) async {
      useScreen(tester, screens['360x780']!);
      final semantics = tester.ensureSemantics();
      for (final w in reachableWorlds(stage)) {
        for (final a in availableActions(stage, w)) {
          if (a.gesture != GestureType.tap) continue;
          await pumpGame(tester, stage, world: w);
          final node = tester.getSemantics(
            find.byKey(ValueKey('object-${a.object}')),
          );
          expect(node.label, stateOf(stage, w, a.object).label);
          node.owner!.performAction(node.id, SemanticsAction.tap);
          await tester.pump();
          expect(worldOf(tester), perform(stage, w, a));
        }
      }
      semantics.dispose();
    });
  }
}
