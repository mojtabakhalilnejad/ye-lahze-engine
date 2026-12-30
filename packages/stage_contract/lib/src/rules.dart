/// The single definition of what a player can do.
///
/// The solver, the golden-path replay, the game screen and the accessible
/// action list must all go through these functions.
library;

import 'model.dart';

/// Smallest supported scene: 320dp wide, 4:5 box (320 x 400 dp).
const double referenceWidthDp = 320, referenceHeightDp = 400;
const double minTouchDp = 48;

ObjectState stateOf(Stage s, World w, String object) =>
    s.objects[object]!.states[w[object]]!;

/// A won world is terminal: nothing is available in it.
bool isWon(Stage s, World w) => s.win.eval(w);

/// Only this stage's own action objects count. An action built elsewhere, or
/// taken from another stage or another parse, is never available.
bool isAvailable(Stage s, World w, StageAction a) =>
    s.actions.any((own) => identical(own, a)) && _allowed(s, w, a);

bool _allowed(Stage s, World w, StageAction a) {
  if (isWon(s, w)) return false;
  if (stateOf(s, w, a.object).hidden) return false;
  if (a.target case final t? when stateOf(s, w, t).hidden) return false;
  return a.when?.eval(w) ?? true;
}

/// Also the content of the accessible action list, in file order.
List<StageAction> availableActions(Stage s, World w) => [
  for (final a in s.actions)
    if (_allowed(s, w, a)) a,
];

World perform(Stage s, World w, StageAction a) {
  if (!isAvailable(s, w, a)) {
    throw StateError('action "${a.id}" is not available');
  }
  return Map.unmodifiable({...w, ...a.set});
}

/// The visible object under a point: the highest layer wins, and it blocks
/// everything below it even if it has no action. [dragging] is ignored so a
/// dragged object does not cover its own drop target.
String? objectAt(Stage s, World w, double x, double y, {String? dragging}) {
  SceneObject? top;
  for (final o in s.objects.values) {
    if (o.id == dragging) continue;
    final st = stateOf(s, w, o.id);
    if (st.hidden || !st.rect.contains(x, y)) continue;
    if (top == null || o.layer > top.layer) top = o;
  }
  return top?.id;
}

/// Turns a finished gesture into an action, or null when nothing answers it.
/// [drop] is the release point and is used by drags only.
StageAction? resolveTouch(
  Stage s,
  World w,
  GestureType gesture,
  (double, double) at, {
  (double, double)? drop,
}) {
  final object = objectAt(s, w, at.$1, at.$2);
  if (object == null) return null;
  String? target;
  if (gesture == GestureType.drag) {
    if (drop == null) return null;
    target = objectAt(s, w, drop.$1, drop.$2, dragging: object);
    if (target == null) return null;
  }
  for (final a in availableActions(s, w)) {
    if (a.gesture == gesture && a.object == object && a.target == target) {
      return a;
    }
  }
  return null;
}

/// The one finger control for an available rotate or scale action.
class Handle {
  const Handle(this.object, this.gesture, this.rect);
  final String object;
  final GestureType gesture;

  /// 48dp at the reference size, centred on a corner of the object and kept
  /// inside the scene. Larger scenes draw it at 48dp around the same corner.
  /// Null when every corner is taken; the validator rejects such stages.
  final RelRect? rect;
}

/// Places every handle on the first corner (bottom left, bottom right, top
/// left, top right) that touches no other object in play and no other handle.
List<Handle> handlesIn(Stage s, World w) {
  final available = availableActions(s, w);
  final inPlay = {
    for (final a in available) ...[a.object, ?a.target],
  };
  final wanted = {
    for (final a in available)
      if (a.gesture == GestureType.rotate || a.gesture == GestureType.scale)
        (a.object, a.gesture),
  };
  const width = minTouchDp / referenceWidthDp;
  const height = minTouchDp / referenceHeightDp;
  final handles = <Handle>[];
  for (final (object, gesture) in wanted) {
    final r = stateOf(s, w, object).rect;
    final taken = [
      for (final id in inPlay)
        if (id != object) stateOf(s, w, id).rect,
      for (final h in handles) ?h.rect,
    ];
    RelRect? spot;
    for (final (x, y) in [
      (r.x, r.y + r.h),
      (r.x + r.w, r.y + r.h),
      (r.x, r.y),
      (r.x + r.w, r.y),
    ]) {
      final box = RelRect(
        (x - width / 2).clamp(0, 1 - width).toDouble(),
        (y - height / 2).clamp(0, 1 - height).toDouble(),
        width,
        height,
      );
      if (taken.any(box.overlaps)) continue;
      spot = box;
      break;
    }
    handles.add(Handle(object, gesture, spot));
  }
  return handles;
}

/// Centre of an uncovered 48dp square of [object], or null if none is left.
/// [handles] count as covers, for touches that start on the object itself.
///
/// Any free square can slide left and up until it meets an edge, so only
/// positions that start at an edge need to be tried.
(double, double)? touchPoint(
  Stage s,
  World w,
  String object, {
  String? dragging,
  List<Handle> handles = const [],
}) {
  final r = stateOf(s, w, object).rect;
  final layer = s.objects[object]!.layer;
  final covers = [
    for (final h in handles) ?h.rect,
    for (final o in s.objects.values)
      if (o.id != object && o.id != dragging && o.layer > layer)
        if (stateOf(s, w, o.id) case final st when !st.hidden) st.rect,
  ];
  const width = minTouchDp / referenceWidthDp;
  const height = minTouchDp / referenceHeightDp;
  for (final y in [r.y, for (final c in covers) c.y + c.h]) {
    for (final x in [r.x, for (final c in covers) c.x + c.w]) {
      if (x < r.x || y < r.y) continue;
      if (x + width > r.x + r.w + 1e-9) continue;
      if (y + height > r.y + r.h + 1e-9) continue;
      final square = RelRect(x, y, width, height);
      if (covers.any(square.overlaps)) continue;
      return (x + width / 2, y + height / 2);
    }
  }
  return null;
}
