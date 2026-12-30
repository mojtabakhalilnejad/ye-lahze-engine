/// Turns raw pointers on the scene into the contract's four gestures.
///
/// Pure Dart, in logical pixels, so every threshold can be tested directly.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;

import 'package:stage_contract/stage_contract.dart' show GestureType;

/// Movement under this is still a tap.
const double tapSlop = 18;

/// Rotation needed for `rotate`, two fingers or handle.
const double rotateThreshold = math.pi / 6;

/// Finger distance ratio needed for a two finger `scale`, in either direction.
const double pinchThreshold = 1.25;

/// Radial movement of the scale handle needed for `scale`.
const double handleScaleThreshold = 24;

/// A one finger control shown beside an object that can be rotated or scaled.
/// Where it goes is decided by `handlesIn` in the contract.
class ScreenHandle {
  const ScreenHandle({
    required this.object,
    required this.gesture,
    required this.area,
    required this.pivot,
  });
  final String object;
  final GestureType gesture;

  /// Where the handle is drawn and touched.
  final Rect area;

  /// Centre of its object.
  final Offset pivot;
}

class Gesture {
  const Gesture(this.type, this.at, {this.drop, this.object});
  final GestureType type;
  final Offset at;

  /// Release point, drags only.
  final Offset? drop;

  /// Set when a handle already says which object is meant.
  final String? object;
}

class GestureInterpreter {
  final _down = <int, Offset>{};
  final _now = <int, Offset>{};
  _Mode _mode = _Mode.idle;
  ScreenHandle? _handle;
  double _travel = 0;
  double _turn = 0;
  double _lastAngle = 0;
  double _spread = 1;

  /// Start and current point of a one finger drag, for drawing.
  (Offset, Offset)? get dragging => _mode == _Mode.single && _travel > tapSlop
      ? (_down.values.single, _now.values.single)
      : null;

  void down(int pointer, Offset p, {ScreenHandle? handle}) {
    if (_mode == _Mode.spent) {
      _down[pointer] = _now[pointer] = p;
      return;
    }
    if (_mode == _Mode.idle) {
      _down[pointer] = _now[pointer] = p;
      _travel = _turn = 0;
      _spread = 1;
      _handle = handle;
      if (handle == null) {
        _mode = _Mode.single;
      } else {
        _mode = _Mode.handle;
        _lastAngle = (p - handle.pivot).direction;
      }
    } else if (_mode == _Mode.single) {
      _down[pointer] = _now[pointer] = p;
      // The pair is measured from where both fingers are now.
      for (final id in _down.keys) {
        _down[id] = _now[id]!;
      }
      _mode = _Mode.pair;
      _lastAngle = _pairVector().direction;
    } else {
      // A third finger, or a second one during a handle gesture, cancels.
      _down[pointer] = _now[pointer] = p;
      _mode = _Mode.spent;
    }
  }

  void move(int pointer, Offset p) {
    if (!_now.containsKey(pointer)) return;
    _now[pointer] = p;
    switch (_mode) {
      case _Mode.single:
        _travel = math.max(_travel, (p - _down[pointer]!).distance);
      case _Mode.pair:
        _addTurn(_pairVector().direction);
        final start = (_down.values.last - _down.values.first).distance;
        if (start > 0) _spread = _pairVector().distance / start;
      case _Mode.handle:
        final v = p - _handle!.pivot;
        if (v.distance > 0) _addTurn(v.direction);
      case _Mode.idle || _Mode.spent:
        break;
    }
  }

  /// Returns the finished gesture, or null if these pointers mean nothing.
  Gesture? up(int pointer, Offset p) {
    if (!_now.containsKey(pointer)) return null;
    move(pointer, p);
    final result = switch (_mode) {
      _Mode.single => _single(pointer),
      _Mode.pair => _pair(),
      _Mode.handle => _handleResult(pointer),
      _Mode.idle || _Mode.spent => null,
    };
    _release(pointer);
    return result;
  }

  void cancel(int pointer) {
    if (_now.containsKey(pointer)) _release(pointer);
  }

  void reset() {
    _down.clear();
    _now.clear();
    _mode = _Mode.idle;
  }

  void _release(int pointer) {
    _down.remove(pointer);
    _now.remove(pointer);
    _mode = _down.isEmpty ? _Mode.idle : _Mode.spent;
  }

  Gesture? _single(int pointer) {
    final from = _down[pointer]!, to = _now[pointer]!;
    if (_travel <= tapSlop) return Gesture(GestureType.tap, from);
    // Dragged away and back again is neither a tap nor a drop.
    if ((to - from).distance <= tapSlop) return null;
    return Gesture(GestureType.drag, from, drop: to);
  }

  Gesture? _pair() {
    final at = (_down.values.first + _down.values.last) / 2;
    final turned = _turn.abs() / rotateThreshold;
    final spread = _spread > 0
        ? math.log(_spread).abs() / math.log(pinchThreshold)
        : 0.0;
    if (turned < 1 && spread < 1) return null;
    return Gesture(
      turned >= spread ? GestureType.rotate : GestureType.scale,
      at,
    );
  }

  Gesture? _handleResult(int pointer) {
    final h = _handle!;
    final done = h.gesture == GestureType.rotate
        ? _turn.abs() >= rotateThreshold
        : ((_now[pointer]! - h.pivot).distance -
                      (_down[pointer]! - h.pivot).distance)
                  .abs() >=
              handleScaleThreshold;
    return done ? Gesture(h.gesture, h.pivot, object: h.object) : null;
  }

  Offset _pairVector() => _now.values.last - _now.values.first;

  void _addTurn(double angle) {
    var d = angle - _lastAngle;
    if (d > math.pi) d -= 2 * math.pi;
    if (d < -math.pi) d += 2 * math.pi;
    _turn += d;
    _lastAngle = angle;
  }
}

enum _Mode { idle, single, pair, handle, spent }
