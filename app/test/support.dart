import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stage_contract/stage_contract.dart';
import 'package:yelahze_app/src/game_screen.dart';
import 'package:yelahze_app/src/pack.dart';
import 'package:yelahze_app/src/progress.dart';
import 'package:yelahze_app/src/theme.dart';

Stage demoStage(String file) =>
    loadStage(File('assets/demo/$file').readAsBytesSync());

List<Stage> demoStages() => [for (final f in demoStageFiles) demoStage(f)];

/// Every world a player can be in, including won ones.
List<World> reachableWorlds(Stage s) {
  String key(World w) => [for (final id in s.objects.keys) w[id]].join('|');
  final seen = {key(s.initialWorld)};
  final queue = [s.initialWorld];
  for (var i = 0; i < queue.length; i++) {
    for (final a in availableActions(s, queue[i])) {
      final next = perform(s, queue[i], a);
      if (seen.add(key(next))) queue.add(next);
    }
  }
  return queue;
}

void useScreen(
  WidgetTester tester,
  Size size, {
  double textScale = 1,
  EdgeInsets insets = EdgeInsets.zero,
}) {
  tester.view.padding = FakeViewPadding(
    left: insets.left,
    top: insets.top,
    right: insets.right,
    bottom: insets.bottom,
  );
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> pumpGame(
  WidgetTester tester,
  Stage stage, {
  World? world,
  Progress? progress,
}) => tester.pumpWidget(
  MaterialApp(
    key: UniqueKey(),
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: GameScreen(
      stage: stage,
      progress: progress ?? Progress(),
      initialWorld: world,
    ),
  ),
);

World worldOf(WidgetTester tester) =>
    tester.state<GameScreenState>(find.byType(GameScreen)).world;

/// Screen position of a point given in contract coordinates.
Offset onScene(WidgetTester tester, (double, double) p) {
  final r = tester.getRect(find.byKey(const Key('scene')));
  return Offset(r.left + p.$1 * r.width, r.top + p.$2 * r.height);
}

Future<void> drag(WidgetTester tester, Offset from, Offset to) async {
  final g = await tester.startGesture(from);
  await g.moveTo(Offset.lerp(from, to, .5)!);
  await g.moveTo(to);
  await g.up();
  await tester.pump();
}

/// Two fingers around [at], turned by [angle] and spread by [ratio].
Future<void> twoFingers(
  WidgetTester tester,
  Offset at, {
  double angle = 0,
  double ratio = 1,
}) async {
  const half = Offset(30, 0);
  final a = await tester.startGesture(at - half, pointer: 11);
  final b = await tester.startGesture(at + half, pointer: 12);
  for (var i = 1; i <= 8; i++) {
    final t = angle * i / 8;
    final v =
        Offset(math.cos(t), math.sin(t)) * (30 * (1 + (ratio - 1) * i / 8));
    await a.moveTo(at - v);
    await b.moveTo(at + v);
  }
  await a.up();
  await b.up();
  await tester.pump();
}

/// Uses the one finger handle of a rotate or scale action.
Future<void> useHandle(WidgetTester tester, StageAction a) async {
  final handle = tester.getCenter(
    find.byKey(ValueKey('handle-${a.object}-${a.gesture.name}')),
  );
  final object = tester.getCenter(find.byKey(ValueKey('object-${a.object}')));
  final v = handle - object;
  final g = await tester.startGesture(handle);
  if (a.gesture == GestureType.rotate) {
    for (var i = 1; i <= 6; i++) {
      final t = v.direction + i * math.pi / 12;
      await g.moveTo(object + Offset(math.cos(t), math.sin(t)) * v.distance);
    }
  } else {
    await g.moveTo(handle + v / v.distance * 40);
  }
  await g.up();
  await tester.pump();
}
