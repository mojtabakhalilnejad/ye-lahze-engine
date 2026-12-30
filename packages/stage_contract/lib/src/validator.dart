import 'loader.dart';
import 'model.dart';
import 'rules.dart';
import 'solver.dart';

/// Semantic checks for one parsed stage. An empty list means valid.
List<String> validateStage(Stage s, {Set<String>? knownSprites}) {
  final errors = <String>[];

  bool stateExists(String object, String state) =>
      s.objects[object]?.states.containsKey(state) ?? false;

  if (s.order < 1) errors.add('order must be 1 or more');
  if (s.hints.length != 2) errors.add('exactly two hints are required');

  for (final o in s.objects.values) {
    if (!o.states.containsKey(o.initial)) {
      errors.add('object ${o.id}: unknown initial state "${o.initial}"');
    }
    for (final MapEntry(key: name, value: st) in o.states.entries) {
      final sprite = st.sprite;
      if (sprite != null &&
          knownSprites != null &&
          !knownSprites.contains(sprite)) {
        errors.add('object ${o.id}.$name: sprite "$sprite" not in manifest');
      }
    }
  }

  void checkCondition(Condition c, String where) {
    for (final leaf in c.leaves) {
      if (!stateExists(leaf.object, leaf.state)) {
        errors.add('$where: unknown state ${leaf.object}.${leaf.state}');
      }
    }
  }

  checkCondition(s.win, 'win');
  for (final a in s.actions) {
    for (final id in [a.object, ?a.target]) {
      if (!s.objects.containsKey(id)) {
        errors.add('action ${a.id}: unknown object "$id"');
      }
    }
    if (a.target == a.object) errors.add('action ${a.id}: target is itself');
    if (a.when case final guard?) checkCondition(guard, 'action ${a.id}');
    for (final e in a.set.entries) {
      if (!stateExists(e.key, e.value)) {
        errors.add('action ${a.id}: unknown state ${e.key}.${e.value}');
      }
    }
    if (a.set.isEmpty && a.feedback == null) {
      errors.add('action ${a.id}: does nothing and says nothing');
    }
  }
  // Later checks assume every reference resolves.
  if (errors.isNotEmpty) return errors;

  errors.addAll(_sizeErrors(s));

  if (isWon(s, s.initialWorld)) {
    errors.add('stage is already won at the start');
    return errors;
  }

  final r = solve(s);
  if (!r.exhausted) {
    errors.add('state space is too large to verify (${r.reachable}+)');
    return errors;
  }
  if (r.shortest == null) {
    errors.add('unsolvable: no sequence of actions reaches the goal');
  } else if (r.deadEnd case final path?) {
    errors.add('dead end after: ${path.join(' > ')}');
  }
  for (final a in s.actions) {
    if (!r.usedActions.contains(a.id)) {
      errors.add('action ${a.id}: can never be performed');
    }
  }
  errors.addAll(_ambiguityErrors(s, r.openWorlds));
  if (_replay(s) case final problem?) errors.add('solution: $problem');
  return errors;
}

/// Checks for a whole pack: declared chapters and mechanics, unique ids and
/// unique order inside a chapter.
List<String> validatePack(PackInfo pack, Iterable<Stage> stages) {
  final errors = <String>[];
  final ids = <String>{};
  final slots = <(String, int)>{};
  for (final s in stages) {
    if (!pack.chapters.contains(s.chapter)) {
      errors.add('${s.id}: chapter "${s.chapter}" is not in pack.json');
    }
    if (!pack.mechanics.contains(s.mechanic)) {
      errors.add('${s.id}: mechanic "${s.mechanic}" is not in pack.json');
    }
    if (!ids.add(s.id)) errors.add('duplicate stage id "${s.id}"');
    if (!slots.add((s.chapter, s.order))) {
      errors.add('duplicate order ${s.order} in chapter ${s.chapter}');
    }
  }
  return errors;
}

List<String> _sizeErrors(Stage s) {
  final errors = <String>{};
  final touchable = {
    for (final a in s.actions) ...[a.object, ?a.target],
  };
  for (final id in touchable) {
    for (final MapEntry(key: name, value: st)
        in s.objects[id]!.states.entries) {
      if (st.hidden) continue;
      if (st.rect.w * referenceWidthDp < minTouchDp ||
          st.rect.h * referenceHeightDp < minTouchDp) {
        errors.add('object $id.$name: smaller than ${minTouchDp.toInt()}dp');
      }
    }
  }
  return errors.toList();
}

/// Checks every reachable, unfinished world: one touch means one action, and
/// every available action can really be touched.
List<String> _ambiguityErrors(Stage s, List<World> worlds) {
  final errors = <String>{};
  final objects = s.objects.values.toList();
  for (final w in worlds) {
    final available = availableActions(s, w);
    final handles = handlesIn(s, w);
    for (final h in handles) {
      if (h.rect == null) {
        errors.add('object ${h.object}: no free corner for a handle');
      }
    }
    final seen = <(GestureType, String, String?), String>{};
    final touched = <String>{};
    for (final a in available) {
      touched.addAll([a.object, ?a.target]);
      final other = seen[(a.gesture, a.object, a.target)];
      if (other != null) {
        errors.add('actions $other and ${a.id} answer the same touch');
      }
      seen[(a.gesture, a.object, a.target)] = a.id;
      if (touchPoint(s, w, a.object) == null) {
        errors.add('action ${a.id}: object ${a.object} is covered');
      } else if ((a.gesture == GestureType.tap ||
              a.gesture == GestureType.drag) &&
          touchPoint(s, w, a.object, handles: handles) == null) {
        errors.add('action ${a.id}: handles leave no room on ${a.object}');
      }
      if (a.target case final t?
          when touchPoint(s, w, t, dragging: a.object) == null) {
        errors.add('action ${a.id}: target $t is covered');
      }
    }
    for (var i = 0; i < objects.length; i++) {
      for (var j = i + 1; j < objects.length; j++) {
        final a = objects[i], b = objects[j];
        if (a.layer != b.layer) continue;
        if (!touched.contains(a.id) && !touched.contains(b.id)) continue;
        final sa = stateOf(s, w, a.id), sb = stateOf(s, w, b.id);
        if (!sa.hidden && !sb.hidden && sa.rect.overlaps(sb.rect)) {
          errors.add('objects ${a.id} and ${b.id} overlap on layer ${a.layer}');
        }
      }
    }
  }
  return errors.toList();
}

String? _replay(Stage s) {
  var world = s.initialWorld;
  for (final id in s.solution) {
    if (isWon(s, world)) return 'continues after the goal at "$id"';
    final a = s.actions.where((a) => a.id == id).firstOrNull;
    if (a == null) return 'unknown action "$id"';
    if (!isAvailable(s, world, a)) {
      return 'action "$id" is not available at that point';
    }
    world = perform(s, world, a);
  }
  return isWon(s, world) ? null : 'does not reach the goal';
}
