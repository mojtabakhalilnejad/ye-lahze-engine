/// The only schema version this build understands.
const int schemaVersion = 1;

/// Closed list; adding a value is a contract change, not a data change.
enum GestureType { tap, drag, rotate, scale }

/// A prompt object is drawn as the question card, inside the scene box.
enum ObjectRole { scene, prompt }

/// Position relative to the scene box, every value in 0..1.
class RelRect {
  const RelRect(this.x, this.y, this.w, this.h);
  final double x, y, w, h;

  bool overlaps(RelRect o) =>
      x < o.x + o.w - _eps &&
      o.x < x + w - _eps &&
      y < o.y + o.h - _eps &&
      o.y < y + h - _eps;

  bool contains(double px, double py) =>
      px >= x && px < x + w && py >= y && py < y + h;

  /// Touching edges are not an overlap, even after decimal rounding.
  static const _eps = 1e-9;
}

class ObjectState {
  const ObjectState({
    required this.sprite,
    required this.label,
    required this.rect,
    required this.hidden,
  });
  final String? sprite;

  /// Screen-reader text. Must describe what is visible, never the answer.
  final String label;
  final RelRect rect;
  final bool hidden;
}

class SceneObject {
  const SceneObject({
    required this.id,
    required this.role,
    required this.layer,
    required this.initial,
    required this.states,
  });
  final String id;
  final ObjectRole role;
  final int layer;
  final String initial;
  final Map<String, ObjectState> states;
}

/// World = current state name of every object.
typedef World = Map<String, String>;

sealed class Condition {
  const Condition();
  bool eval(World w);
  Iterable<Is> get leaves;
}

class Is extends Condition {
  const Is(this.object, this.state);
  final String object, state;
  @override
  bool eval(World w) => w[object] == state;
  @override
  Iterable<Is> get leaves => [this];
}

class All extends Condition {
  const All(this.of);
  final List<Condition> of;
  @override
  bool eval(World w) => of.every((c) => c.eval(w));
  @override
  Iterable<Is> get leaves => of.expand((c) => c.leaves);
}

class AnyOf extends Condition {
  const AnyOf(this.of);
  final List<Condition> of;
  @override
  bool eval(World w) => of.any((c) => c.eval(w));
  @override
  Iterable<Is> get leaves => of.expand((c) => c.leaves);
}

class Not extends Condition {
  const Not(this.of);
  final Condition of;
  @override
  bool eval(World w) => !of.eval(w);
  @override
  Iterable<Is> get leaves => of.leaves;
}

class StageAction {
  const StageAction({
    required this.id,
    required this.gesture,
    required this.object,
    required this.target,
    required this.label,
    required this.when,
    required this.set,
    required this.feedback,
  });
  final String id;
  final GestureType gesture;
  final String object;

  /// Drop target; required for drag, forbidden otherwise.
  final String? target;

  /// Neutral wording for the accessible action list.
  final String label;

  /// Extra guard. Not the whole rule: see `isAvailable` in rules.dart.
  final Condition? when;

  /// Object id -> next state. Empty for a harmless wrong move.
  final Map<String, String> set;
  final String? feedback;
}

class Stage {
  const Stage({
    required this.id,
    required this.chapter,
    required this.order,
    required this.mechanic,
    required this.title,
    required this.prompt,
    required this.objects,
    required this.actions,
    required this.win,
    required this.hints,
    required this.why,
    required this.joke,
    required this.solution,
  });
  final String id, title, prompt, why, joke;

  /// Ids from the pack's own `pack.json`; the engine gives them no meaning.
  final String chapter, mechanic;
  final int order;
  final Map<String, SceneObject> objects;
  final List<StageAction> actions;
  final Condition win;
  final List<String> hints;

  /// Golden path of action ids, replayed by the validator.
  final List<String> solution;

  World get initialWorld =>
      Map.unmodifiable({for (final o in objects.values) o.id: o.initial});
}
