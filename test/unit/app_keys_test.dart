import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contract tests for `AppKeys` (AGENTS.md: critical UI nodes mount semantic
/// keys). Dart has no runtime reflection in Flutter, so the declarations are
/// read from source; the grammar of `app_keys.dart` is deliberately simple.
void main() {
  final source = File('lib/core/constants/app_keys.dart').readAsStringSync();

  // static const name = Key('value');
  final constantKeys = {
    for (final m in RegExp(
      r"static const (\w+) = Key\(\s*'([^']+)'\s*,?\s*\);",
    ).allMatches(source))
      m.group(1)!: m.group(2)!,
  };

  // static ValueKey<String> name(Type param) => ValueKey('prefix_$param');
  final factoryKeys = {
    for (final m in RegExp(
      r"static ValueKey<String> (\w+)\((\w+) \w+\)\s*=>\s*ValueKey\(\s*'([^'$]*)\$\{?\w+\}?'\s*,?\s*\);",
    ).allMatches(source))
      m.group(1)!: (paramType: m.group(2)!, prefix: m.group(3)!),
  };

  test('declarations are parsed (guards the source grammar)', () {
    final declared = RegExp(
      r'^\s*static ',
      multiLine: true,
    ).allMatches(source).length;
    expect(constantKeys, isNotEmpty);
    expect(factoryKeys, isNotEmpty);
    expect(
      constantKeys.length + factoryKeys.length,
      declared,
      reason:
          'Every AppKeys member must be a `static const x = Key(...)` or a '
          '`static ValueKey<String> x(T id) => ValueKey(\'prefix_\$id\')`.',
    );
  });

  test('every key value is unique', () {
    final seen = <String, String>{};
    final duplicates = <String>[];
    for (final MapEntry(key: name, value: value) in constantKeys.entries) {
      final previous = seen[value];
      if (previous != null) duplicates.add('$value ($previous, $name)');
      seen[value] = name;
    }
    expect(duplicates, isEmpty);
  });

  test('every key value is snake_case', () {
    final snake = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*$');
    final prefix = RegExp(r'^[a-z][a-z0-9]*(_[a-z0-9]+)*_$');
    expect(constantKeys.values.where((v) => !snake.hasMatch(v)), isEmpty);
    expect(
      factoryKeys.values.map((f) => f.prefix).where((p) => !prefix.hasMatch(p)),
      isEmpty,
    );
  });

  test('parameterised keys can never collide', () {
    final problems = <String>[];
    final factories = factoryKeys.entries.toList();
    for (final a in factories) {
      // A String-parameterised factory whose prefix starts another factory's
      // prefix can produce the same value: a('subtree_x') == b('x').
      for (final b in factories) {
        if (a.key == b.key) continue;
        if (a.value.paramType == 'String' &&
            b.value.prefix.startsWith(a.value.prefix)) {
          problems.add('${a.key} can produce ${b.key} values');
        }
      }
      for (final constant in constantKeys.entries) {
        if (constant.value.startsWith(a.value.prefix)) {
          problems.add('${a.key} can produce ${constant.key}');
        }
      }
    }
    expect(problems, isEmpty);
  });

  test('every key is mounted somewhere in lib/', () {
    final usage = StringBuffer();
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is File &&
          entity.path.endsWith('.dart') &&
          !entity.path.endsWith('app_keys.dart')) {
        usage.write(entity.readAsStringSync());
      }
    }
    final text = usage.toString();
    final unused = [
      ...constantKeys.keys,
      ...factoryKeys.keys,
    ].where((name) => !text.contains('AppKeys.$name')).toList();
    expect(unused, isEmpty, reason: 'Remove dead keys or mount them.');
  });
}
