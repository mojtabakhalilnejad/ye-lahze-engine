import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yelahze_app/main.dart';
import 'package:yelahze_app/src/pack.dart';
import 'package:yelahze_app/src/progress.dart';
import 'package:yelahze_app/src/progress_store.dart';

import 'support.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('progress'));
  tearDown(() => dir.deleteSync(recursive: true));

  ProgressStore store() => ProgressStore(dir);

  test('stars, hints and skips survive a restart', () {
    Progress(store())
      ..seeHint('a', 1)
      ..solve('a')
      ..skip('b');
    final p = Progress(store());
    expect((p.starsOf('a'), p.hintsOf('a'), p.isSkipped('b')), (2, 1, true));
    expect(p.solve('a'), 2, reason: 'a seen hint still caps a replay');
  });

  test('a damaged file falls back to the last good one', () {
    Progress(store())
      ..solve('a')
      ..solve('b');
    for (final damage in [
      'not json',
      '',
      '[1]',
      '{"version":2,"stars":{},"hints":{},"skipped":[]}',
      '{"version":1,"stars":{"a":9},"hints":{},"skipped":[]}',
      '{"version":1,"stars":{},"hints":{},"skipped":[3]}',
      ' ' * 70000,
    ]) {
      store().file.writeAsStringSync(damage);
      expect(Progress(store()).starsOf('a'), 3);
    }
    store().file.writeAsBytesSync([0xff, 0xfe, 0x80]);
    expect(Progress(store()).starsOf('a'), 3);
  });

  test('saving over a damaged file keeps the good backup', () {
    Progress(store())
      ..solve('a')
      ..solve('b');
    store().file.writeAsStringSync('broken');
    store().save(SaveData(stars: {'c': 1}));
    expect(store().backup.readAsStringSync(), contains('"a":3'));
    expect(store().load().stars, {'c': 1});
  });

  test('a stop between the two renames keeps the change being saved', () {
    Progress(store()).solve('a');
    final stopping = store()..betweenRenames = () => throw StateError('killed');
    expect(() => Progress(stopping).solve('b'), throwsStateError);
    expect(store().file.existsSync(), isFalse);
    expect(store().backup.existsSync(), isTrue);
    final p = Progress(store());
    expect((p.starsOf('a'), p.starsOf('b')), (3, 3));
    p.solve('c');
    expect(Progress(store()).starsOf('b'), 3);
  });

  test('a second stop after a recovery still keeps the recovered change', () {
    Progress(store()).solve('a');
    final first = store()..betweenRenames = () => throw StateError('killed');
    expect(() => Progress(first).solve('b'), throwsStateError);
    final second = store()
      ..duringWrite = (temporary) {
        temporary.writeAsStringSync('{"version":1,');
        throw StateError('killed');
      };
    expect(() => Progress(second).solve('c'), throwsStateError);
    final p = Progress(store());
    expect((p.starsOf('a'), p.starsOf('b'), p.starsOf('c')), (3, 3, null));
  });

  test('a half written temporary file falls back to the backup', () {
    Progress(store())
      ..solve('a')
      ..solve('b');
    store().file.deleteSync();
    File('${dir.path}/progress.json.tmp').writeAsStringSync('{"version":1,');
    expect(Progress(store()).starsOf('a'), 3);
  });

  test('a save too big to be read back is not written', () {
    Progress(store()).solve('a');
    final big = SaveData(skipped: {for (var i = 0; i < 9000; i++) 'stage-$i'});
    expect(store().save(big), isFalse);
    expect(store().load().stars, {'a': 3});
  });

  test('only ids and levels of the saved contract get in', () {
    final p = Progress(store())..solve('a');
    expect(() => p.solve('Not An Id'), throwsArgumentError);
    expect(() => p.skip(''), throwsArgumentError);
    expect(() => p.seeHint('a', 3), throwsRangeError);
    expect(() => p.seeHint('a', 0), throwsRangeError);
    expect(Progress(store()).starsOf('a'), 3);
    for (final bad in [
      '{"version":1,"stars":{"A B":1},"hints":{},"skipped":[]}',
      '{"version":1,"stars":{},"hints":{},"skipped":["../x"]}',
    ]) {
      expect(SaveData.decode(bad), isNull);
    }
  });

  test('nothing saved, or nowhere to save, starts empty and keeps playing', () {
    expect(Progress(store()).starsOf('a'), isNull);
    final gone = Progress(ProgressStore(Directory('${dir.path}/missing')));
    expect(gone.solve('a'), 3);
    expect(gone.starsOf('a'), 3);
  });

  test('the directory comes from Android, and may be absent', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('ir.yelahze/storage');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'no');
    });
    expect(await openProgressStore(), isNull);
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'filesDir' ? dir.path : null,
    );
    expect((await openProgressStore())!.directory.path, dir.path);
  });

  testWidgets('the app shows saved stars and the build marker', (tester) async {
    useScreen(tester, const Size(360, 780));
    Progress(store()).solve('demo-layers');
    final pack = (await tester.runAsync(() => loadDemoPack(rootBundle)))!;
    await tester.pumpWidget(
      YeLahzeApp(pack: pack, progress: Progress(store())),
    );
    expect(find.text('★★★'), findsOneWidget);
    expect(find.text('ساخت: dev'), findsOneWidget);
  });
}
