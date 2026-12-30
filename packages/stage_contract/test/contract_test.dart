import 'dart:convert';
import 'dart:io';

import 'package:stage_contract/stage_contract.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

/// Two switches; the lamp needs both, in order a then b.
Json base() => jsonDecode(jsonEncode(_base)) as Json;

final Json _base = {
  'schemaVersion': 1,
  'id': 'test-stage',
  'chapter': 'home',
  'order': 1,
  'mechanic': 'order',
  'title': 'آزمون',
  'prompt': 'چراغ را روشن کن.',
  'objects': [
    for (final (id, x) in [('a', 0.0), ('b', 0.5)])
      {
        'id': id,
        'layer': 1,
        'rect': {'x': x, 'y': 0.1, 'w': 0.3, 'h': 0.3},
        'initial': 'off',
        'states': {
          'off': {'sprite': 'off', 'label': 'خاموش'},
          'on': {'sprite': 'on', 'label': 'روشن'},
        },
      },
  ],
  'actions': [
    {
      'id': 'press-a',
      'gesture': 'tap',
      'object': 'a',
      'label': 'کلید اول',
      'set': {'a': 'on'},
    },
    {
      'id': 'press-b',
      'gesture': 'tap',
      'object': 'b',
      'label': 'کلید دوم',
      'when': {'object': 'a', 'state': 'on'},
      'set': {'b': 'on'},
    },
  ],
  'win': {
    'all': [
      {'object': 'a', 'state': 'on'},
      {'object': 'b', 'state': 'on'},
    ],
  },
  'hints': ['یک', 'دو'],
  'why': 'چون هر دو لازم بود.',
  'joke': 'روشن شد!',
  'solution': ['press-a', 'press-b'],
};

Json obj(Json s, int i) => (s['objects']! as List<Object?>)[i]! as Json;
Json act(Json s, int i) => (s['actions']! as List<Object?>)[i]! as Json;

void rejects(String name, void Function(Json) change, String message) {
  test('parser rejects $name', () {
    final s = base();
    change(s);
    expect(
      () => parseStage(s),
      throwsA(
        isA<ContractException>().having((e) => '$e', 'text', contains(message)),
      ),
    );
  });
}

void invalid(
  String name,
  void Function(Json) change,
  String message, {
  Set<String>? sprites,
}) {
  test('validator reports $name', () {
    final s = base();
    change(s);
    expect(
      validateStage(parseStage(s), knownSprites: sprites),
      contains(contains(message)),
    );
  });
}

void main() {
  test('base stage is valid and solved in two steps', () {
    final s = parseStage(base());
    expect(validateStage(s, knownSprites: {'on', 'off'}), isEmpty);
    expect(solve(s).shortest, ['press-a', 'press-b']);
  });

  rejects('a future version', (s) => s['schemaVersion'] = 2, 'unsupported');
  rejects('unknown keys', (s) => s['script'] = 'eval()', 'unknown keys');
  rejects('a missing key', (s) => s.remove('why'), 'is missing');
  rejects(
    'an unknown gesture',
    (s) => act(s, 0)['gesture'] = 'shake',
    'must be one of',
  );
  rejects(
    'a drag without target',
    (s) => act(s, 0)['gesture'] = 'drag',
    'required for drag',
  );
  rejects(
    'a tap with target',
    (s) => act(s, 0)['target'] = 'b',
    'required for drag',
  );
  rejects(
    'a rect outside the scene',
    (s) => (obj(s, 1)['rect']! as Json)['x'] = 0.9,
    'inside the scene',
  );
  rejects('a path as sprite id', (s) {
    ((obj(s, 0)['states']! as Json)['on']! as Json)['sprite'] = '../secret';
  }, 'not a valid id');
  rejects('duplicate object ids', (s) => obj(s, 1)['id'] = 'a', 'duplicate');
  rejects(
    'duplicate action ids',
    (s) => act(s, 1)['id'] = 'press-a',
    'duplicate',
  );
  rejects('an empty condition', (s) => s['win'] = {'all': <Object>[]}, 'list');
  rejects('deep nesting', (s) {
    Object c = {'object': 'a', 'state': 'on'};
    for (var i = 0; i < 6; i++) {
      c = {'not': c};
    }
    s['win'] = c;
  }, 'too deeply');

  invalid('an unknown win state', (s) {
    s['win'] = {'object': 'a', 'state': 'broken'};
  }, 'unknown state a.broken');
  invalid(
    'an unknown action object',
    (s) => act(s, 0)['object'] = 'ghost',
    'unknown object "ghost"',
  );
  invalid('a missing sprite', (_) {}, 'not in manifest', sprites: {'on'});
  invalid('a silent no-op', (s) => act(s, 0).remove('set'), 'says nothing');
  invalid('one hint only', (s) => s['hints'] = ['یک'], 'two hints');
  invalid(
    'a tiny touch area',
    (s) => (obj(s, 0)['rect']! as Json)['w'] = 0.1,
    'smaller than 48dp',
  );
  invalid(
    'overlapping touch areas',
    (s) => (obj(s, 1)['rect']! as Json)['x'] = 0.2,
    'overlap',
  );
  invalid('an already won stage', (s) {
    s['win'] = {'object': 'a', 'state': 'off'};
  }, 'already won');
  invalid('an unsolvable stage', (s) {
    act(s, 1)['when'] = {
      'not': {'object': 'b', 'state': 'off'},
    };
  }, 'unsolvable');
  invalid('a dead end', (s) {
    // Pressing b first is allowed but blocks a for good.
    act(s, 1).remove('when');
    act(s, 0)['when'] = {'object': 'b', 'state': 'off'};
  }, 'dead end after: press-b');
  invalid('an unreachable action', (s) {
    act(s, 0)['when'] = {'object': 'b', 'state': 'off'};
    (s['actions']! as List<Object?>).add({
      'id': 'never',
      'gesture': 'tap',
      'object': 'a',
      'label': 'هیچ‌وقت',
      'when': {
        'all': [
          {'object': 'a', 'state': 'off'},
          {'object': 'b', 'state': 'on'},
        ],
      },
      'feedback': 'نه',
    });
  }, 'never: can never be performed');
  invalid(
    'a solution that is not available',
    (s) => s['solution'] = ['press-b'],
    'not available',
  );
  invalid(
    'a solution that stops early',
    (s) => s['solution'] = ['press-a'],
    'does not reach the goal',
  );
  invalid(
    'a solution that runs on',
    (s) => s['solution'] = ['press-a', 'press-b', 'press-a'],
    'continues after the goal',
  );

  test('solver says so when the limit stops it', () {
    expect(solve(parseStage(base()), limit: 1).exhausted, isFalse);
  });

  test('"any" accepts either branch', () {
    final s = base();
    s['win'] = {'any': (s['win']! as Json)['all']};
    s['solution'] = ['press-a'];
    act(s, 1).remove('when');
    expect(validateStage(parseStage(s)), isEmpty);
  });

  test('pack rejects repeated ids and slots', () {
    final s = parseStage(base());
    const info = PackInfo(chapters: ['home'], mechanics: ['order']);
    expect(validatePack(info, [s, s]), hasLength(2));
    const other = PackInfo(chapters: ['x'], mechanics: ['y']);
    expect(validatePack(other, [s]), hasLength(2));
  });

  for (final (name, json) in <(String, Object?)>[
    (
      'a missing list',
      {
        'chapters': ['a'],
      },
    ),
    (
      'an extra key',
      {
        'chapters': ['a'],
        'mechanics': ['b'],
        'c': 1,
      },
    ),
    (
      'an empty list',
      {
        'chapters': <String>[],
        'mechanics': ['b'],
      },
    ),
    (
      'a repeated id',
      {
        'chapters': ['a', 'a'],
        'mechanics': ['b'],
      },
    ),
    (
      'a bad id',
      {
        'chapters': ['A'],
        'mechanics': ['b'],
      },
    ),
  ]) {
    test('pack.json with $name is refused', () {
      expect(
        () => loadPackInfo(utf8.encode(jsonEncode(json))),
        throwsA(isA<ContractException>()),
      );
    });
  }

  group('availability', () {
    // b is hidden until a is pressed; b has no guard of its own.
    Json hiddenB() {
      final s = base();
      (obj(s, 1)['states']! as Json)['gone'] = {'hidden': true};
      obj(s, 1)['initial'] = 'gone';
      act(s, 1).remove('when');
      return s;
    }

    test('a hidden object cannot be tapped, so the stage is unsolvable', () {
      final s = parseStage(hiddenB());
      final tapB = s.actions[1];
      expect(isAvailable(s, s.initialWorld, tapB), isFalse);
      expect(() => perform(s, s.initialWorld, tapB), throwsStateError);
      expect(solve(s).shortest, isNull);
      expect(validateStage(s), contains(contains('unsolvable')));
    });

    test('it can be tapped once another action reveals it', () {
      final json = hiddenB();
      act(json, 0)['set'] = {'a': 'on', 'b': 'off'};
      act(json, 0)['when'] = {'object': 'a', 'state': 'off'};
      final s = parseStage(json);
      expect(validateStage(s), isEmpty);
      expect(solve(s).shortest, ['press-a', 'press-b']);
    });

    test('a drag to a hidden target is not available until revealed', () {
      final json = hiddenB();
      act(json, 1).addAll({'gesture': 'drag', 'object': 'a', 'target': 'b'});
      final hidden = parseStage(json);
      expect(solve(hidden).usedActions, {'press-a'});
      expect(solve(hidden).shortest, isNull);

      act(json, 0)['set'] = {'a': 'on', 'b': 'off'};
      act(json, 0)['when'] = {'object': 'a', 'state': 'off'};
      expect(validateStage(parseStage(json)), isEmpty);
    });

    test('an action made outside the stage is refused', () {
      final s = parseStage(base());
      const forged = StageAction(
        id: 'press-a',
        gesture: GestureType.tap,
        object: 'a',
        target: null,
        label: 'x',
        when: null,
        set: {'a': 'on', 'b': 'on'},
        feedback: null,
      );
      expect(isAvailable(s, s.initialWorld, forged), isFalse);
      expect(() => perform(s, s.initialWorld, forged), throwsStateError);
    });

    test('an action of another stage with the same objects is refused', () {
      final s = parseStage(base());
      final other = parseStage(base()..['id'] = 'other-stage');
      final a = other.actions.first;
      expect(isAvailable(other, other.initialWorld, a), isTrue);
      expect(isAvailable(s, s.initialWorld, a), isFalse);
      expect(() => perform(s, s.initialWorld, a), throwsStateError);
    });

    test('nothing in a parsed stage can be edited afterwards', () {
      final json = base();
      act(json, 1)['when'] = {
        'any': [
          {'object': 'a', 'state': 'on'},
        ],
      };
      final s = parseStage(json);
      final a = s.objects['a']!;
      final edits = <String, void Function()>{
        'objects': () => s.objects.remove('a'),
        'states': () => a.states['off'] = a.states['on']!,
        'actions': () => s.actions.clear(),
        'set': () => s.actions.first.set['b'] = 'on',
        'guard': () => (s.actions[1].when! as AnyOf).of.clear(),
        'win': () => (s.win as All).of.clear(),
        'hints': () => s.hints.clear(),
        'solution': () => s.solution.clear(),
        'first world': () => s.initialWorld['a'] = 'on',
        'next world': () =>
            perform(s, s.initialWorld, s.actions.first)['b'] = 'on',
      };
      edits.forEach((name, edit) {
        expect(edit, throwsUnsupportedError, reason: name);
      });
      expect(isAvailable(s, s.initialWorld, s.actions[1]), isFalse);
      expect(validateStage(s), isEmpty);
    });

    test('changing the source JSON later does not change the stage', () {
      final json = base();
      final s = parseStage(json);
      (act(json, 0)['set']! as Json)['b'] = 'on';
      (json['win']! as Json).clear();
      (json['solution']! as List<Object?>).clear();
      expect(validateStage(s), isEmpty);
    });

    test('pack info and manifest cannot be edited afterwards', () {
      List<int> bytes(Object? json) => utf8.encode(jsonEncode(json));
      final info = loadPackInfo(
        bytes({
          'chapters': ['a'],
          'mechanics': ['b'],
        }),
      );
      final sprites = loadManifest(
        bytes({
          'tv': {'status': 'planned'},
        }),
      );
      expect(() => info.chapters.add('x'), throwsUnsupportedError);
      expect(() => info.mechanics.add('x'), throwsUnsupportedError);
      expect(() => sprites['tv'] = true, throwsUnsupportedError);
    });

    test('nothing is available after the goal', () {
      final s = parseStage(base());
      expect(availableActions(s, {'a': 'on', 'b': 'on'}), isEmpty);
    });
  });

  group('ambiguity', () {
    Json twin(Map<String, Object?> when) => {
      'id': 'twin',
      'gesture': 'tap',
      'object': 'a',
      'label': 'همزاد',
      'when': when,
      'set': {'a': 'off'},
    };

    test('same touch, two actions, only in a later world', () {
      final s = base();
      (s['actions']! as List<Object?>).add(
        twin({'object': 'a', 'state': 'on'}),
      );
      expect(
        validateStage(parseStage(s)),
        contains('actions press-a and twin answer the same touch'),
      );
    });

    test('same touch with exclusive guards is fine', () {
      final s = base();
      act(s, 0)['when'] = {'object': 'a', 'state': 'off'};
      (s['actions']! as List<Object?>).add(
        twin({'object': 'a', 'state': 'on'}),
      );
      expect(validateStage(parseStage(s)), isEmpty);
    });

    test('overlap that appears after a move is reported', () {
      final s = base();
      ((obj(s, 0)['states']! as Json)['on']! as Json)['rect'] = {
        'x': 0.4,
        'y': 0.1,
        'w': 0.3,
        'h': 0.3,
      };
      expect(
        validateStage(parseStage(s)),
        contains('objects a and b overlap on layer 1'),
      );
    });

    Json covered(double w) {
      final s = base();
      (s['objects']! as List<Object?>).add({
        'id': 'lid',
        'layer': 2,
        'rect': {'x': 0.0, 'y': 0.1, 'w': w, 'h': 0.3},
        'initial': 'on',
        'states': {
          'on': {'sprite': 'lid', 'label': 'درپوش'},
        },
      });
      return s;
    }

    test('a fully covered object is reported', () {
      expect(
        validateStage(parseStage(covered(0.3))),
        contains('action press-a: object a is covered'),
      );
    });

    test('a partly covered object is fine while 48dp stays free', () {
      expect(validateStage(parseStage(covered(0.14))), isEmpty);
      expect(
        validateStage(parseStage(covered(0.16))),
        contains('action press-a: object a is covered'),
      );
    });

    test('the top object takes the touch even without an action', () {
      final s = parseStage(covered(0.14));
      final w = s.initialWorld;
      expect(resolveTouch(s, w, GestureType.tap, (0.05, 0.2)), isNull);
      expect(resolveTouch(s, w, GestureType.tap, (0.2, 0.2))?.id, 'press-a');
    });
  });

  group('handles', () {
    // a turns; b is tapped after that and sits where the test puts it.
    Json turning(Map<String, double> aRect, Map<String, double> bRect) {
      final s = base();
      act(s, 0)['gesture'] = 'rotate';
      act(s, 1).remove('when');
      obj(s, 0)['rect'] = aRect;
      obj(s, 1)['rect'] = bRect;
      return s;
    }

    Map<String, double> rect(double x, double y, double w, double h) => {
      'x': x,
      'y': y,
      'w': w,
      'h': h,
    };

    test('takes the first corner that is free', () {
      final s = parseStage(
        turning(rect(0.3, 0.3, 0.3, 0.3), rect(0.1, 0.61, 0.25, 0.2)),
      );
      expect(validateStage(s), isEmpty);
      final h = handlesIn(s, s.initialWorld).single;
      expect(h.gesture, GestureType.rotate);
      expect(h.rect!.contains(0.6, 0.6), isTrue);
    });

    test('stays inside the scene', () {
      final s = parseStage(
        turning(rect(0, 0.7, 0.3, 0.3), rect(0.5, 0.1, 0.3, 0.3)),
      );
      final r = handlesIn(s, s.initialWorld).single.rect!;
      expect(r.x, 0);
      expect(r.y + r.h, closeTo(1, 1e-9));
    });

    test('a stage with no free corner is reported', () {
      final s = turning(rect(0.4, 0.4, 0.2, 0.2), rect(0, 0, 1, 1));
      obj(s, 1)['layer'] = 0;
      expect(
        validateStage(parseStage(s)),
        contains('object a: no free corner for a handle'),
      );
    });

    test('scenery that takes no part does not block a corner', () {
      final s = turning(rect(0.4, 0.1, 0.2, 0.2), rect(0.4, 0.6, 0.2, 0.2));
      (s['objects']! as List<Object?>).add({
        'id': 'wall',
        'layer': 0,
        'rect': rect(0, 0, 1, 1),
        'initial': 'on',
        'states': {
          'on': {'sprite': 'wall', 'label': 'دیوار'},
        },
      });
      expect(validateStage(parseStage(s)), isEmpty);
    });

    test('rotate and scale on one object get different corners', () {
      final s = base();
      act(s, 0)['gesture'] = 'rotate';
      act(s, 1).addAll({'gesture': 'scale', 'object': 'a'});
      act(s, 1).remove('when');
      final stage = parseStage(s);
      final [one, two] = handlesIn(stage, stage.initialWorld);
      expect(one.rect!.overlaps(two.rect!), isFalse);
    });

    test('a handle must leave room to tap its own object', () {
      Json both(double size) {
        final s = turning(rect(0.4, 0.4, size, size), rect(0, 0, 0.2, 0.2));
        (s['actions']! as List<Object?>).add({
          'id': 'poke-a',
          'gesture': 'tap',
          'object': 'a',
          'label': 'زدن',
          'feedback': 'نه',
        });
        return s;
      }

      expect(validateStage(parseStage(both(0.3))), isEmpty);
      expect(
        validateStage(parseStage(both(0.16))),
        contains('action poke-a: handles leave no room on a'),
      );
    });
  });

  group('loader', () {
    void refuses(String name, String Function(String) change, String message) {
      test('refuses $name', () {
        final text = change(jsonEncode(base()));
        expect(
          () => loadStage(utf8.encode(text)),
          throwsA(
            isA<ContractException>().having(
              (e) => '$e',
              'text',
              contains(message),
            ),
          ),
        );
      });
    }

    refuses(
      'a repeated key',
      (t) => t.replaceFirst('{', '{"order":2,'),
      'repeats the key "order"',
    );
    refuses(
      'a repeated key hidden by an escape',
      (t) => t.replaceFirst('{', r'{"\u006frder":2,'),
      'repeats the key "order"',
    );
    refuses('a large file', (t) => t + ' ' * maxFileBytes, 'larger than');
    refuses('deep nesting', (_) => '[' * 30000 + ']' * 30000, 'deeper than');
    refuses('too many values', (_) => '[${'1,' * 6000}1]', 'more than');
    refuses('broken JSON', (t) => t.substring(1), 'not valid UTF-8 JSON');
    refuses(
      'an unpaired surrogate',
      (t) => t.replaceFirst('روشن شد!', r'\ud800'),
      'U+D800',
    );
    refuses(
      'a control character',
      (t) => t.replaceFirst('روشن شد!', r'a\u0007b'),
      'U+0007',
    );
    refuses(
      'a direction override',
      (t) => t.replaceFirst('روشن شد!', 'a\u202Eb'),
      'U+202E',
    );

    test('refuses malformed UTF-8', () {
      expect(
        () => loadStage([0x22, 0xC3, 0x28, 0x22]),
        throwsA(isA<ContractException>()),
      );
    });

    test('accepts the Persian zero-width non-joiner and quoted braces', () {
      final s = base()..['joke'] = 'می‌شه! {"a": [1]}';
      expect(loadStage(utf8.encode(jsonEncode(s))).joke, s['joke']);
    });

    test('a hidden state sprite obeys the id rule', () {
      final s = base();
      (obj(s, 1)['states']! as Json)['gone'] = {
        'hidden': true,
        'sprite': '../secret',
      };
      expect(() => parseStage(s), throwsA(isA<ContractException>()));
    });

    final ready = {
      'status': 'ready',
      'path': 'sprites/tv.png',
      'sha256': 'a' * 64,
      'author': 'Ye Lahze',
      'license': 'proprietary',
    };
    Map<String, bool> manifest(Object? json) =>
        loadManifest(utf8.encode(jsonEncode(json)));

    test('manifest accepts planned and complete ready entries', () {
      expect(
        manifest({
          'tv': ready,
          'cat': {'status': 'planned'},
        }),
        {'tv': true, 'cat': false},
      );
    });

    for (final (name, entry) in <(String, Object?)>[
      ('no object', 'planned'),
      ('no status', <String, Object?>{}),
      ('an unknown status', {'status': 'done'}),
      ('an extra key', {'status': 'planned', 'url': 'x'}),
      ('a missing license', {...ready}..remove('license')),
      ('a path outside sprites', {...ready, 'path': 'sprites/../key.png'}),
      ('a short hash', {...ready, 'sha256': 'abc'}),
    ]) {
      test('manifest refuses $name', () {
        expect(
          () => manifest({'tv': entry}),
          throwsA(isA<ContractException>()),
        );
      });
    }
    test('manifest refuses a bad id', () {
      expect(
        () => manifest({'../tv': ready}),
        throwsA(isA<ContractException>()),
      );
    });
  });

  group('example', () {
    for (final f in Directory('example/stages').listSync().cast<File>()) {
      final s = loadStage(f.readAsBytesSync());
      test('${s.id} is valid', () => expect(validateStage(s), isEmpty));
      test('${s.id}: wrong moves never win and never block', () {
        final wrong = s.actions.where((a) => !s.solution.contains(a.id));
        var w = s.initialWorld;
        for (final a in [...wrong, ...wrong]) {
          if (!isAvailable(s, w, a)) continue;
          w = perform(s, w, a);
          expect(isWon(s, w), isFalse, reason: a.id);
          expect(a.feedback, isNotNull, reason: a.id);
        }
        for (final id in s.solution) {
          w = perform(s, w, s.actions.firstWhere((a) => a.id == id));
        }
        expect(isWon(s, w), isTrue);
      });
      test('${s.id}: touch and the action list allow the same moves', () {
        const n = 20;
        final grid = [
          for (var i = 0; i < n; i++)
            for (var j = 0; j < n; j++) ((i + 0.5) / n, (j + 0.5) / n),
        ];
        for (final w in solve(s).openWorlds) {
          final listed = availableActions(s, w).map((a) => a.id).toSet();
          // List -> touch: the promised touch point performs that action.
          for (final a in availableActions(s, w)) {
            final t = a.target;
            final hit = resolveTouch(
              s,
              w,
              a.gesture,
              touchPoint(s, w, a.object)!,
              drop: t == null ? null : touchPoint(s, w, t, dragging: a.object),
            );
            expect(hit?.id, a.id);
          }
          // Touch -> list: no point performs anything else.
          final touched = <String>{
            for (final g in GestureType.values)
              for (final p in grid)
                if (g == GestureType.drag)
                  for (final q in grid) ?resolveTouch(s, w, g, p, drop: q)?.id
                else
                  ?resolveTouch(s, w, g, p)?.id,
          };
          expect(touched, listed);
        }
      });
    }
  });
}
