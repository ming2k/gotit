import 'dart:convert';
import 'dart:io';

import 'package:ezp/ezp.dart';
import 'package:test/test.dart';

void main() {
  final schema = EzpSchema.build();
  final defs = schema[r'$defs']! as Map<String, Object?>;

  Set<String> propertyKeys(Map<String, Object?> object) =>
      (object['properties']! as Map<String, Object?>).keys.toSet();

  test('committed schema file matches the generator', () {
    final file = File(EzpSchema.committedPath);
    expect(
      file.readAsStringSync(),
      EzpSchema.encode(),
      reason:
          'Regenerate with `dart run ezp schema -o ${EzpSchema.committedPath}`.',
    );
  });

  test('schema is valid JSON with the draft 2020-12 dialect', () {
    final decoded = jsonDecode(EzpSchema.encode()) as Map<String, Object?>;
    expect(decoded[r'$schema'], 'https://json-schema.org/draft/2020-12/schema');
    expect(decoded[r'$id'], EzpSchema.id);
  });

  test('object properties mirror the validator key sets', () {
    expect(propertyKeys(schema), EzpSpec.rootKeys);
    expect(
      propertyKeys(defs['node']! as Map<String, Object?>),
      EzpSpec.nodeKeys,
    );
    expect(
      propertyKeys(defs['question']! as Map<String, Object?>),
      EzpSpec.questionKeys,
    );
    expect(
      propertyKeys(defs['choice']! as Map<String, Object?>),
      EzpSpec.choiceKeys,
    );
  });

  test(
    'question type enum lists every authorable type and has a branch each',
    () {
      final question = defs['question']! as Map<String, Object?>;
      final typeEnum =
          ((question['properties']! as Map<String, Object?>)['type']!
                  as Map<String, Object?>)['enum']!
              as List<Object?>;
      final authorable = QuestionType.authorable.map((t) => t.protocolValue);
      expect(typeEnum, authorable);

      final branches = (question['allOf']! as List<Object?>)
          .cast<Map<String, Object?>>()
          .map(
            (b) =>
                (((b['if']! as Map<String, Object?>)['properties']!
                        as Map<String, Object?>)['type']!
                    as Map<String, Object?>)['const'],
          );
      expect(branches.toSet(), authorable.toSet());
    },
  );
}
