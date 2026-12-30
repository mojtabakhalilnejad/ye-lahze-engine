/// Reads untrusted bytes. Everything that enters the app passes through here.
library;

import 'dart:convert';

import 'model.dart';
import 'parser.dart';

const int maxFileBytes = 64 * 1024;
const int maxDepth = 16;
const int maxNodes = 5000;

Stage loadStage(List<int> bytes) => parseStage(decodeStrict(bytes));

class PackInfo {
  const PackInfo({required this.chapters, required this.mechanics});

  /// In display order.
  final List<String> chapters, mechanics;
}

/// Reads `pack.json`: `{"chapters": [ids], "mechanics": [ids]}`.
PackInfo loadPackInfo(List<int> bytes) {
  final json = decodeStrict(bytes);
  if (json is! Map<String, Object?> || json.length != 2) {
    throw const ContractException(
      r'$',
      'must hold exactly "chapters" and "mechanics"',
    );
  }
  List<String> ids(String key) {
    final v = json[key];
    if (v is! List || v.isEmpty || v.toSet().length != v.length) {
      throw ContractException('\$.$key', 'must be a non-empty unique list');
    }
    return List.unmodifiable([
      for (final id in v)
        if (id is String && isValidId(id))
          id
        else
          throw ContractException('\$.$key', 'has an invalid id'),
    ]);
  }

  return PackInfo(chapters: ids('chapters'), mechanics: ids('mechanics'));
}

/// Sprite id -> true once the real file is present, false while planned.
Map<String, bool> loadManifest(List<int> bytes) {
  final json = decodeStrict(bytes);
  if (json is! Map<String, Object?>) {
    throw const ContractException(r'$', 'must be an object');
  }
  return Map.unmodifiable({
    for (final e in json.entries) e.key: _spriteReady(e.key, e.value),
  });
}

bool _spriteReady(String id, Object? value) {
  final path = '\$.$id';
  if (!isValidId(id)) throw ContractException(path, 'is not a valid id');
  if (value is! Map<String, Object?>) {
    throw ContractException(path, 'must be an object');
  }
  final ready = switch (value['status']) {
    'planned' => false,
    'ready' => true,
    _ => throw ContractException('$path.status', 'must be planned or ready'),
  };
  final patterns = {
    'status': RegExp(r'^[a-z]+$'),
    if (ready) ...{
      'path': RegExp(r'^sprites/[a-z0-9_-]+\.(png|webp|svg)$'),
      'sha256': RegExp(r'^[0-9a-f]{64}$'),
      'author': RegExp(r'\S'),
      'license': RegExp(r'\S'),
    },
  };
  for (final key in {...patterns.keys, ...value.keys}) {
    final v = value[key];
    final ok = patterns[key]?.hasMatch(v is String ? v : '') ?? false;
    if (!ok) throw ContractException('$path.$key', 'is missing or not allowed');
    if (unsafeCharacter(v! as String) case final c?) {
      throw ContractException('$path.$key', 'contains $c');
    }
  }
  return ready;
}

/// `jsonDecode` with limits on size, depth and node count, and without its
/// silent "last duplicate key wins" behaviour.
Object? decodeStrict(List<int> bytes) {
  Never fail(String m) => throw ContractException(r'$', m);
  if (bytes.length > maxFileBytes) fail('is larger than $maxFileBytes bytes');
  final Object? json;
  final String text;
  try {
    text = utf8.decode(bytes);
    json = jsonDecode(text);
  } on FormatException catch (e) {
    fail('is not valid UTF-8 JSON: ${e.message}');
  }

  // The text is valid JSON from here on, so a string before ":" is a key.
  final keys = <Set<String>?>[];
  var nodes = 0;
  for (final m in _token.allMatches(text)) {
    final t = m[0]!;
    if (t == '{' || t == '[') {
      keys.add(t == '{' ? {} : null);
      if (keys.length > maxDepth) fail('is nested deeper than $maxDepth');
    } else if (t == '}' || t == ']') {
      keys.removeLast();
      continue;
    } else if (m[1] case final raw? when m[2] != null) {
      final key = jsonDecode(raw) as String;
      if (!keys.last!.add(key)) fail('repeats the key ${jsonEncode(key)}');
      continue;
    }
    if (++nodes > maxNodes) fail('has more than $maxNodes values');
  }
  return json;
}

final _token = RegExp(r'("(?:[^"\\]|\\.)*")(\s*:)?|[{}\[\]]|[^\s,:{}\[\]"]+');

/// Names the first character that must not reach the screen, if any. The
/// zero-width non-joiner stays allowed because Persian spelling needs it.
String? unsafeCharacter(String s) {
  for (final c in s.runes) {
    final bad =
        c < 0x20 ||
        (c >= 0x7F && c < 0xA0) ||
        (c >= 0xD800 && c <= 0xDFFF) || // unpaired surrogate
        c == 0x061C ||
        c == 0x200B ||
        (c >= 0x200D && c <= 0x200F) ||
        (c >= 0x2028 && c <= 0x202E) ||
        (c >= 0x2060 && c <= 0x206F) ||
        c == 0xFEFF ||
        (c >= 0xFDD0 && c <= 0xFDEF) ||
        (c & 0xFFFE) == 0xFFFE;
    if (bad) return 'U+${c.toRadixString(16).toUpperCase().padLeft(4, '0')}';
  }
  return null;
}
