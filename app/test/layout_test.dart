// The touchable scene is never smaller than the size the contract checks, and
// every screen, however small, can still be played to the end.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stage_contract/stage_contract.dart';

import 'support.dart';

enum Mode { touch, list }

const bars = EdgeInsets.only(top: 24, bottom: 48);
const notch = EdgeInsets.only(left: 48, right: 24, top: 24);
const sides = EdgeInsets.symmetric(horizontal: 16);

const screens = <(Size, EdgeInsets, Mode)>[
  // Portrait, with and without system bars.
  (Size(320, 640), EdgeInsets.zero, Mode.touch),
  (Size(320, 568), EdgeInsets.zero, Mode.touch),
  (Size(320, 568), bars, Mode.touch),
  (Size(360, 640), bars, Mode.touch),
  (Size(412, 915), bars, Mode.touch),
  // Landscape and short.
  (Size(800, 480), EdgeInsets.zero, Mode.touch),
  (Size(915, 500), notch, Mode.touch),
  (Size(640, 360), notch, Mode.list),
  (Size(568, 320), EdgeInsets.zero, Mode.list),
  (Size(320, 480), bars, Mode.list),
  // Narrower than the reference scene.
  (Size(320, 700), sides, Mode.list),
  (Size(240, 320), EdgeInsets.zero, Mode.list),
  (Size(360, 120), EdgeInsets.zero, Mode.list),
];

Future<void> press(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void expectFullSize(WidgetTester tester) {
  for (final e in find.bySubtype<ButtonStyleButton>().evaluate()) {
    final size = tester.getRect(find.byWidget(e.widget)).size;
    expect(size.height, greaterThanOrEqualTo(minTouchDp - .01));
    expect(size.width, greaterThanOrEqualTo(minTouchDp - .01));
  }
}

void main() {
  for (final stage in demoStages()) {
    for (final (size, insets, mode) in screens) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('${stage.id} at $size $insets text $scale', (tester) async {
          useScreen(tester, size, textScale: scale, insets: insets);
          await pumpGame(tester, stage);
          expect(tester.takeException(), isNull);
          final scene = find.byKey(const Key('scene'));
          if (mode == Mode.touch) {
            final box = tester.getSize(scene);
            expect(box.width, greaterThanOrEqualTo(referenceWidthDp - .01));
            expect(box.height, greaterThanOrEqualTo(referenceHeightDp - .01));
          } else {
            expect(scene, findsNothing);
          }
          // Win through the list, open or inline, scrolling as needed.
          for (final id in stage.solution) {
            if (mode == Mode.touch) {
              await press(tester, find.text('کارها'));
            }
            await tester.scrollUntilVisible(
              find.byKey(ValueKey('action-$id')),
              40,
              scrollable: find.byType(Scrollable).last,
              maxScrolls: 200,
            );
            if (size.height > 200) expectFullSize(tester);
            await press(tester, find.byKey(ValueKey('action-$id')));
          }
          expect(isWon(stage, worldOf(tester)), isTrue);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('no room at all neither divides by zero nor throws', (
    tester,
  ) async {
    for (final size in const [Size(360, 0), Size(0, 640)]) {
      useScreen(tester, size);
      await pumpGame(tester, demoStages().first);
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets('a short page scrolls, but not by dragging the scene', (
    tester,
  ) async {
    useScreen(tester, const Size(320, 568), insets: bars);
    final s = demoStages().first; // demo-shapes
    await pumpGame(tester, s);
    final page = find.descendant(
      of: find.byKey(const Key('page')),
      matching: find.byType(Scrollable),
    );
    double offset() =>
        tester.state<ScrollableState>(page.first).position.pixels;
    final before = offset();
    final a = s.actions.firstWhere((a) => a.id == 'disc-to-slot');
    await drag(
      tester,
      onScene(tester, touchPoint(s, s.initialWorld, a.object)!),
      onScene(
        tester,
        touchPoint(s, s.initialWorld, a.target!, dragging: a.object)!,
      ),
    );
    await tester.pumpAndSettle();
    expect(offset(), before);
    expect(worldOf(tester), perform(s, s.initialWorld, a));

    // The same swipe on the card above the scene does scroll.
    final top = tester.getRect(find.byKey(const Key('scene'))).top;
    await tester.dragFrom(Offset(160, top - 20), const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(offset(), greaterThan(before));
  });
}
