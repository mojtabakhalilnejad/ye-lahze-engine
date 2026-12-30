import 'package:flutter/foundation.dart';

/// Stars and hints for this run. Saving to disk is not part of the prototype.
class Progress extends ChangeNotifier {
  final _stars = <String, int>{};
  final _hints = <String, int>{};
  final _skipped = <String>{};

  int? starsOf(String stage) => _stars[stage];
  int hintsOf(String stage) => _hints[stage] ?? 0;
  bool isSkipped(String stage) => _skipped.contains(stage);

  void seeHint(String stage, int level) {
    if (level > hintsOf(stage)) _hints[stage] = level;
    notifyListeners();
  }

  /// 3 without hints, 2 after the first, 1 after the second. Seen hints keep
  /// capping replays, and a replay never lowers the best result.
  int solve(String stage) {
    final earned = 3 - hintsOf(stage);
    final best = _stars[stage];
    if (best == null || earned > best) _stars[stage] = earned;
    _skipped.remove(stage);
    notifyListeners();
    return earned;
  }

  void skip(String stage) {
    if (!_stars.containsKey(stage)) _skipped.add(stage);
    notifyListeners();
  }
}
