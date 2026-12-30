import 'dart:io';

import 'package:stage_contract/stage_contract.dart';

/// Usage: dart run bin/validate.dart [--release] PACK_DIR
///
/// PACK_DIR holds `pack.json`, `sprites.json` and `stages/*.json`. `--release` also
/// refuses sprites that are only planned. Exits 1 on any error.
void main(List<String> args) {
  final release = args.contains('--release');
  final rest = args.where((a) => a != '--release').toList();
  if (rest.length != 1) {
    stderr.writeln('usage: validate [--release] PACK_DIR');
    exit(64);
  }
  final dir = rest.single;
  var failed = false;
  void report(String where, Object message) {
    failed = true;
    stderr.writeln('ERROR $where: $message');
  }

  var sprites = <String, bool>{};
  try {
    sprites = loadManifest(File('$dir/sprites.json').readAsBytesSync());
  } on ContractException catch (e) {
    report('sprites.json', e);
  }
  if (release) {
    for (final e in sprites.entries.where((e) => !e.value)) {
      report('sprites.json', '${e.key} is only planned');
    }
  }

  final files =
      Directory('$dir/stages')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  if (files.isEmpty) report('stages', 'no stage files found');

  final stages = <Stage>[];
  for (final f in files) {
    final name = f.uri.pathSegments.last;
    try {
      final s = loadStage(f.readAsBytesSync());
      stages.add(s);
      final errors = [
        if (name != '${s.id}.json') 'file name must be ${s.id}.json',
        ...validateStage(s, knownSprites: sprites.keys.toSet()),
      ];
      for (final e in errors) {
        report(name, e);
      }
      if (errors.isEmpty) {
        final r = solve(s);
        stdout.writeln(
          'OK $name: ${r.reachable} worlds, shortest ${r.shortest!.length}',
        );
      }
    } on ContractException catch (e) {
      report(name, e);
    }
  }
  try {
    final info = loadPackInfo(File('$dir/pack.json').readAsBytesSync());
    for (final e in validatePack(info, stages)) {
      report('pack', e);
    }
  } on ContractException catch (e) {
    report('pack.json', e);
  }
  exit(failed ? 1 : 0);
}
