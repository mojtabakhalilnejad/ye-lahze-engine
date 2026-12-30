import 'loader.dart';
import 'model.dart';

/// Structural error with a JSON path, e.g. `$.actions[2].target`.
class ContractException implements Exception {
  const ContractException(this.path, this.message);
  final String path, message;
  @override
  String toString() => '$path: $message';
}

/// Parses decoded JSON strictly: unknown keys and wrong types are errors.
/// Every collection in the result is unmodifiable.
Stage parseStage(Object? json) {
  final r = _Obj(json, r'$');
  final version = r.integer('schemaVersion');
  if (version != schemaVersion) {
    throw ContractException(
      r'$.schemaVersion',
      'unsupported version $version, expected $schemaVersion',
    );
  }
  final objects = <String, SceneObject>{};
  for (final o in r.objects('objects', max: 40)) {
    final obj = _object(o);
    if (objects.containsKey(obj.id)) o.fail('duplicate object id "${obj.id}"');
    objects[obj.id] = obj;
  }
  final actions = <StageAction>[];
  for (final a in r.objects('actions', max: 80)) {
    final action = _action(a);
    if (actions.any((x) => x.id == action.id)) {
      a.fail('duplicate action id "${action.id}"');
    }
    actions.add(action);
  }
  final stage = Stage(
    id: r.id('id'),
    chapter: r.id('chapter'),
    order: r.integer('order'),
    mechanic: r.id('mechanic'),
    title: r.text('title', max: 30),
    prompt: r.text('prompt', max: 90),
    objects: Map.unmodifiable(objects),
    actions: List.unmodifiable(actions),
    win: _condition(r.take('win'), r'$.win', 0),
    hints: r.strings('hints', max: 160),
    why: r.text('why', max: 220),
    joke: r.text('joke', max: 160),
    solution: r.strings('solution', max: 60),
  );
  r.done();
  return stage;
}

SceneObject _object(_Obj o) {
  final rect = _rect(o.child('rect'));
  final states = <String, ObjectState>{};
  final raw = o.child('states');
  for (final name in raw.keys) {
    if (!_idPattern.hasMatch(name)) raw.fail('bad state name "$name"');
    final s = raw.child(name);
    final hidden = s.boolean('hidden', orElse: false);
    states[name] = ObjectState(
      hidden: hidden,
      sprite: hidden && !s.has('sprite') ? null : s.id('sprite'),
      label: hidden
          ? s.optionalText('label', max: 100) ?? ''
          : s.text('label', max: 100),
      rect: s.has('rect') ? _rect(s.child('rect')) : rect,
    );
    s.done();
  }
  if (states.isEmpty) raw.fail('at least one state is required');
  if (states.length > 16) raw.fail('has more than 16 states');
  final result = SceneObject(
    id: o.id('id'),
    role: o.has('role') ? o.oneOf('role', ObjectRole.values) : ObjectRole.scene,
    layer: o.integer('layer'),
    initial: o.id('initial'),
    states: Map.unmodifiable(states),
  );
  o.done();
  return result;
}

RelRect _rect(_Obj r) {
  final v = RelRect(r.number('x'), r.number('y'), r.number('w'), r.number('h'));
  if (v.x < 0 || v.y < 0 || v.w <= 0 || v.h <= 0) r.fail('must be positive');
  if (v.x + v.w > 1.000001 || v.y + v.h > 1.000001) {
    r.fail('must stay inside the scene (0..1)');
  }
  r.done();
  return v;
}

StageAction _action(_Obj a) {
  final gesture = a.oneOf('gesture', GestureType.values);
  final target = a.has('target') ? a.id('target') : null;
  if ((gesture == GestureType.drag) != (target != null)) {
    a.fail('"target" is required for drag and forbidden for other gestures');
  }
  final set = <String, String>{};
  if (a.has('set')) {
    final s = a.child('set');
    for (final k in s.keys) {
      set[k] = s.id(k);
    }
  }
  final result = StageAction(
    id: a.id('id'),
    gesture: gesture,
    object: a.id('object'),
    target: target,
    label: a.text('label', max: 60),
    when: a.has('when')
        ? _condition(a.take('when'), '${a.path}.when', 0)
        : null,
    set: Map.unmodifiable(set),
    feedback: a.optionalText('feedback', max: 120),
  );
  a.done();
  return result;
}

Condition _condition(Object? json, String path, int depth) {
  if (depth > 4) throw ContractException(path, 'nested too deeply');
  final o = _Obj(json, path);
  List<Condition> list(String key) {
    final v = o.take(key);
    if (v is! List || v.isEmpty) o.fail('"$key" must be a non-empty list');
    if (v.length > 16) o.fail('"$key" has more than 16 entries');
    return List.unmodifiable([
      for (var i = 0; i < v.length; i++)
        _condition(v[i], '$path.$key[$i]', depth + 1),
    ]);
  }

  final Condition c;
  if (o.has('all')) {
    c = All(list('all'));
  } else if (o.has('any')) {
    c = AnyOf(list('any'));
  } else if (o.has('not')) {
    c = Not(_condition(o.take('not'), '$path.not', depth + 1));
  } else {
    c = Is(o.id('object'), o.id('state'));
  }
  o.done();
  return c;
}

final _idPattern = RegExp(r'^[a-z][a-z0-9_-]{0,47}$');

bool isValidId(String s) => _idPattern.hasMatch(s);

/// JSON object reader that remembers which keys were consumed.
class _Obj {
  _Obj(Object? json, this.path) : _m = _asMap(json, path);
  final String path;
  final Map<String, Object?> _m;
  final _used = <String>{};

  static Map<String, Object?> _asMap(Object? json, String path) {
    if (json is Map<String, Object?>) return json;
    throw ContractException(path, 'must be an object');
  }

  Never fail(String message) => throw ContractException(path, message);
  Never _bad(String key, String m) => throw ContractException('$path.$key', m);

  Iterable<String> get keys => _m.keys;
  bool has(String key) => _m.containsKey(key);

  Object? take(String key) {
    _used.add(key);
    if (!_m.containsKey(key)) _bad(key, 'is missing');
    return _m[key];
  }

  _Obj child(String key) => _Obj(take(key), '$path.$key');

  List<_Obj> objects(String key, {required int max}) {
    final v = take(key);
    if (v is! List || v.isEmpty) _bad(key, 'must be a non-empty list');
    if (v.length > max) _bad(key, 'has more than $max entries');
    return [for (var i = 0; i < v.length; i++) _Obj(v[i], '$path.$key[$i]')];
  }

  List<String> strings(String key, {required int max}) {
    final v = take(key);
    if (v is! List) _bad(key, 'must be a list');
    if (v.length > 200) _bad(key, 'has more than 200 entries');
    return List.unmodifiable([
      for (var i = 0; i < v.length; i++) _text(v[i], '$key[$i]', max),
    ]);
  }

  String _text(Object? v, String key, int max) {
    if (v is! String || v.trim().isEmpty) _bad(key, 'must be non-empty text');
    if (v.runes.length > max) _bad(key, 'is longer than $max characters');
    if (unsafeCharacter(v) case final c?) _bad(key, 'contains $c');
    return v;
  }

  String text(String key, {required int max}) => _text(take(key), key, max);
  String? optionalText(String key, {required int max}) =>
      has(key) ? text(key, max: max) : null;

  String id(String key) {
    final v = take(key);
    if (v is! String || !_idPattern.hasMatch(v)) _bad(key, 'is not a valid id');
    return v;
  }

  int integer(String key) {
    final v = take(key);
    if (v is! int) _bad(key, 'must be an integer');
    return v;
  }

  double number(String key) {
    final v = take(key);
    if (v is! num || !v.isFinite) _bad(key, 'must be a finite number');
    return v.toDouble();
  }

  bool boolean(String key, {required bool orElse}) {
    if (!has(key)) return orElse;
    final v = take(key);
    if (v is! bool) _bad(key, 'must be true or false');
    return v;
  }

  T oneOf<T extends Enum>(String key, List<T> values) {
    final v = take(key);
    for (final e in values) {
      if (e.name == v) return e;
    }
    _bad(key, 'must be one of ${values.map((e) => e.name).join(', ')}');
  }

  void done() {
    final extra = _m.keys.toSet().difference(_used);
    if (extra.isNotEmpty) fail('unknown keys: ${extra.join(', ')}');
  }
}
