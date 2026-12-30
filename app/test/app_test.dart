import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stage_contract/stage_contract.dart';
import 'package:yelahze_app/main.dart';
import 'package:yelahze_app/src/pack.dart';
import 'package:yelahze_app/src/progress.dart';

import 'support.dart';

List<int> demoBytes(String path) => File(path).readAsBytesSync();

void main() {
  test('bundled demo files are exact copies of the synthetic pack', () {
    for (final (copy, source) in [
      ('pack.json', 'pack.json'),
      for (final f in demoStageFiles) (f, 'stages/$f'),
    ]) {
      expect(
        demoBytes('assets/demo/$copy'),
        demoBytes('../packages/stage_contract/example/$source'),
      );
    }
  });

  testWidgets('play, hints cap stars, next stage, skip and reset', (
    tester,
  ) async {
    useScreen(tester, const Size(360, 780));
    final pack = (await tester.runAsync(() => loadDemoPack(rootBundle)))!;
    expect(pack.stages.map((s) => s.id), ['demo-shapes', 'demo-layers']);
    await tester.pumpWidget(YeLahzeApp(pack: pack));

    await tester.tap(find.byKey(const ValueKey('stage-demo-layers')));
    await tester.pumpAndSettle();
    final layers = pack.stages.last;
    await tester.tap(find.text('راهنما'));
    await tester.pumpAndSettle();
    expect(find.text(layers.hints[0]), findsOneWidget);
    await tester.tap(find.text('باشه'));
    await tester.pumpAndSettle();

    Future<void> byList(String id) async {
      await tester.tap(find.text('کارها'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('action-$id')));
      await tester.pumpAndSettle();
    }

    await byList('open-panel');
    await tester.tap(find.byTooltip('بازنشانی'));
    await tester.pump();
    expect(worldOf(tester), layers.initialWorld);
    await byList('open-panel');
    await byList('light-star');
    expect(find.text('★★☆'), findsOneWidget);
    expect(find.text(layers.why, findRichText: true), findsNothing);
    expect(find.text('چرا این بود؟ ${layers.why}'), findsOneWidget);
    await tester.tap(find.text('مراحل'));
    await tester.pumpAndSettle();
    expect(find.text('★★☆'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stage-demo-shapes')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رد کردن'));
    await tester.pumpAndSettle();
    expect(find.text('بعداً برمی‌گردم'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stage-demo-shapes')));
    await tester.pumpAndSettle();
    for (final id in pack.stages.first.solution) {
      await byList(id);
    }
    await tester.tap(find.text('مرحلهٔ بعد'));
    await tester.pumpAndSettle();
    expect(find.text(layers.title), findsOneWidget);
    expect(worldOf(tester), layers.initialWorld);
  });

  testWidgets('a pack can bring its own art and chapter names', (tester) async {
    useScreen(tester, const Size(360, 780));
    final pack = (await tester.runAsync(() => loadDemoPack(rootBundle)))!;
    await tester.pumpWidget(
      YeLahzeApp(
        pack: pack,
        chapterNames: const {'demo': 'فصل من'},
        spriteBuilder: (sprite) =>
            SizedBox.expand(key: ValueKey('art-$sprite')),
      ),
    );
    expect(find.text('فصل من'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stage-demo-shapes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('art-button-off')), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('art-button-off'))),
      tester.getSize(find.byKey(const ValueKey('object-button'))),
    );
  });

  testWidgets('a long prompt wraps on its card instead of shrinking', (
    tester,
  ) async {
    useScreen(tester, const Size(360, 780));
    const prompt = 'این یک سؤال ساختگی و بلند است که باید در چند خط بیاید.';
    final json = jsonDecode(
      File('assets/demo/demo-layers.json').readAsStringSync(),
    ) as Map<String, Object?>;
    json['prompt'] = prompt;
    await pumpGame(tester, loadStage(utf8.encode(jsonEncode(json))));
    final text = find.text(prompt);
    final onScreen = tester.getRect(text).width;
    expect(onScreen / tester.getSize(text).width, greaterThan(.7));
  });

  test('seen hints cap later results and a replay never lowers the best', () {
    final p = Progress();
    expect(p.solve('a'), 3);
    p.seeHint('a', 2);
    expect(p.solve('a'), 1);
    expect(p.starsOf('a'), 3);
    p.seeHint('b', 1);
    expect(p.solve('b'), 2);
    p.seeHint('b', 1);
    expect(p.solve('b'), 2);
  });
}
