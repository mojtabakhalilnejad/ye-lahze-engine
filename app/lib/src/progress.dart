import 'package:flutter/foundation.dart';
import 'package:stage_contract/stage_contract.dart' show isValidId;

import 'progress_store.dart';

/// Stars, hints and skips. Saved after every change when there is a [store].
/// A half finished stage is not saved.
class Progress extends ChangeNotifier {
  Progress([this.store]) : _data = store?.load() ?? SaveData();
  final ProgressStore? store;
  final SaveData _data;

  int? starsOf(String stage) => _data.stars[stage];
  int hintsOf(String stage) => _data.hints[stage] ?? 0;
  bool isSkipped(String stage) => _data.skipped.contains(stage);

  // Only what the saved contract accepts may enter: one bad entry would make
  // the whole file unreadable.
  void _check(String stage) {
    if (!isValidId(stage)) throw ArgumentError.value(stage, 'stage');
  }

  void seeHint(String stage, int level) {
    _check(stage);
    RangeError.checkValueInInterval(level, 1, 2, 'level');
    if (level > hintsOf(stage)) _data.hints[stage] = level;
    _changed();
  }

  /// 3 without hints, 2 after the first, 1 after the second. Seen hints keep
  /// capping replays, and a replay never lowers the best result.
  int solve(String stage) {
    _check(stage);
    final earned = 3 - hintsOf(stage);
    final best = _data.stars[stage];
    if (best == null || earned > best) _data.stars[stage] = earned;
    _data.skipped.remove(stage);
    _changed();
    return earned;
  }

  void skip(String stage) {
    _check(stage);
    if (!_data.stars.containsKey(stage)) _data.skipped.add(stage);
    _changed();
  }

  void _changed() {
    store?.save(_data);
    notifyListeners();
  }
}

/// What the app starts with: the saved progress where the phone can keep it.
Future<Progress> loadProgress() async => Progress(await openProgressStore());
