import 'package:flutter/services.dart';
import 'package:stage_contract/stage_contract.dart';

/// Only the synthetic demo pack ships with the prototype. Real stages live
/// outside the engine and must never be copied into `assets/demo`.
const demoStageFiles = ['demo-shapes.json', 'demo-layers.json'];

class Pack {
  const Pack(this.info, this.stages);
  final PackInfo info;

  /// Sorted by chapter display order, then by order inside the chapter.
  final List<Stage> stages;
}

Future<Pack> loadDemoPack(AssetBundle bundle) async {
  Future<List<int>> read(String name) async {
    final data = await bundle.load('assets/demo/$name');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  final info = loadPackInfo(await read('pack.json'));
  final stages = [for (final f in demoStageFiles) loadStage(await read(f))];
  final errors = [
    ...validatePack(info, stages),
    for (final s in stages)
      for (final e in validateStage(s)) '${s.id}: $e',
  ];
  if (errors.isNotEmpty) throw StateError(errors.join('\n'));
  stages.sort((a, b) {
    final c = info.chapters
        .indexOf(a.chapter)
        .compareTo(info.chapters.indexOf(b.chapter));
    return c != 0 ? c : a.order.compareTo(b.order);
  });
  return Pack(info, stages);
}
