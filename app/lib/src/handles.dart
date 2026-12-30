import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import 'package:stage_contract/stage_contract.dart';

import 'gestures.dart';

Rect pixelRect(RelRect r, Size scene) => Rect.fromLTWH(
  r.x * scene.width,
  r.y * scene.height,
  r.w * scene.width,
  r.h * scene.height,
);

const _reference = Size(referenceWidthDp, referenceHeightDp);

/// The contract's handles on a scene of any size. It picks the corner at the
/// reference size; here the handle is drawn around that same corner. A handle
/// is 48dp, and shrinks with a scene smaller than the reference so that it can
/// never reach further than the contract checked. A handle with no free corner
/// is left out: two fingers and the action list still work.
List<ScreenHandle> placeHandles(Stage s, World w, Size scene) {
  final side = minTouchDp * math.min(1.0, scene.width / referenceWidthDp);
  Offset inside(Offset c, Size box, double size) => Offset(
    c.dx.clamp(size / 2, math.max(size / 2, box.width - size / 2)),
    c.dy.clamp(size / 2, math.max(size / 2, box.height - size / 2)),
  );
  List<Offset> corners(Rect r) => [
    r.bottomLeft,
    r.bottomRight,
    r.topLeft,
    r.topRight,
  ];

  final result = <ScreenHandle>[];
  for (final h in handlesIn(s, w)) {
    final spot = h.rect;
    if (spot == null) continue;
    final object = stateOf(s, w, h.object).rect;
    final chosen = pixelRect(spot, _reference).center;
    final corner = corners(pixelRect(object, _reference)).indexWhere(
      (c) => (inside(c, _reference, minTouchDp) - chosen).distance < .01,
    );
    final rect = pixelRect(object, scene);
    result.add(
      ScreenHandle(
        object: h.object,
        gesture: h.gesture,
        area: Rect.fromCenter(
          center: inside(corners(rect)[corner], scene, side),
          width: side,
          height: side,
        ),
        pivot: rect.center,
      ),
    );
  }
  return result;
}
