import 'dart:convert';

import '../model/question_type.dart';
import '../spec.dart';

/// JSON Schema (draft 2020-12) for the `data.json` manifest.
///
/// The schema is generated from [EzpSpec] and [QuestionType], so it cannot
/// drift from the validator's key sets or type list. It captures structure,
/// per-type required and forbidden fields, and answer arity. Rules that JSON
/// Schema cannot express (answers matching choice keys, balanced cloze markers,
/// maximum node depth, at least one answerable question) are stated in
/// `description`s and enforced by `PackageValidator`, which stays authoritative.
abstract final class EzpSchema {
  /// Canonical `$id` of the version-2 schema.
  static const String id =
      'https://raw.githubusercontent.com/ming2k/gotit/main/packages/ezp/schema/ezp-v2.schema.json';

  /// Repository-relative path of the committed schema file.
  static const String committedPath = 'schema/ezp-v2.schema.json';

  /// The schema as a JSON-compatible map.
  static Map<String, Object?> build() {
    final answerValue = {
      'type': ['string', 'number', 'boolean'],
      'description': 'Numbers and booleans are read as their string form.',
    };

    Map<String, Object?> forbid(Iterable<String> keys) => {
      for (final key in keys) key: false,
    };

    Map<String, Object?> branch(
      QuestionType type, {
      List<String> required = const [],
      List<String> forbidden = const [],
      Map<String, Object?> extra = const {},
    }) => {
      'if': {
        'properties': {
          'type': {'const': type.protocolValue},
        },
      },
      'then': {
        'required': ['type', ...required],
        'properties': {...forbid(forbidden), ...extra},
      },
    };

    return {
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      r'$id': id,
      'title':
          'ezp question-bank manifest (data.json), version '
          '${EzpSpec.version}',
      'description':
          'Root manifest of an .ezp archive. The archive is a ZIP file with '
          'exactly one ${EzpSpec.dataFileName} at its root; every other entry '
          'is an asset referenced by relative path from Markdown content.',
      'type': 'object',
      'additionalProperties': false,
      'required': ['format', 'version', 'name', 'nodes'],
      'properties': {
        'format': {'const': EzpSpec.formatName},
        'version': {'const': EzpSpec.version},
        'name': {r'$ref': r'#/$defs/nonEmptyText'},
        'description': {'type': 'string'},
        'nodes': {
          'type': 'array',
          'minItems': 1,
          'items': {r'$ref': r'#/$defs/node'},
          'description':
              'Chapters. The package must contain at least one answerable '
              'question in total (validator rule).',
        },
      },
      r'$defs': {
        'nonEmptyText': {'type': 'string', 'pattern': r'\S'},
        'contentFormat': {
          'type': 'string',
          'default': EzpSpec.defaultContentFormat,
        },
        'node': {
          'type': 'object',
          'additionalProperties': false,
          'description':
              'A chapter or section. Nesting deeper than '
              '${EzpSpec.maxNodeDepth} levels below a root node is rejected '
              '(validator rule).',
          'properties': {
            'title': {'type': 'string'},
            'questions': {
              'type': 'array',
              'items': {r'$ref': r'#/$defs/question'},
            },
            'children': {
              'type': 'array',
              'items': {r'$ref': r'#/$defs/node'},
            },
          },
        },
        'choice': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['key'],
          'properties': {
            'key': {r'$ref': r'#/$defs/nonEmptyText'},
            'content': {'type': 'string'},
            'format': {r'$ref': r'#/$defs/contentFormat'},
          },
          'description':
              'Keys are unique per question, case-insensitively '
              '(validator rule).',
        },
        'answer': {
          'oneOf': [
            answerValue,
            {'type': 'array', 'minItems': 1, 'items': answerValue},
          ],
        },
        'question': {
          'type': 'object',
          'additionalProperties': false,
          'required': ['type'],
          'properties': {
            'type': {
              'enum': [
                for (final type in QuestionType.authorable) type.protocolValue,
              ],
            },
            'content': {'type': 'string'},
            'choices': {
              'type': 'array',
              'minItems': 1,
              'items': {r'$ref': r'#/$defs/choice'},
            },
            'answer': {r'$ref': r'#/$defs/answer'},
            'explanation': {'type': 'string'},
            'front': {'type': 'string'},
            'back': {'type': 'string'},
            'format': {r'$ref': r'#/$defs/contentFormat'},
            'questions': {
              'type': 'array',
              'minItems': 1,
              'items': {r'$ref': r'#/$defs/passageChild'},
            },
          },
          'allOf': [
            branch(
              QuestionType.multipleChoice,
              required: ['content', 'choices', 'answer'],
              forbidden: ['front', 'back', 'questions'],
              extra: {
                'content': {r'$ref': r'#/$defs/nonEmptyText'},
                'answer': {
                  r'$ref': r'#/$defs/answer',
                  'description':
                      'One or more choice keys; more than one makes '
                      'the question multi-select. Each must match a choice key '
                      'and appear once (validator rule).',
                },
              },
            ),
            branch(
              QuestionType.trueFalse,
              required: ['content', 'choices', 'answer'],
              forbidden: ['front', 'back', 'questions'],
              extra: {
                'content': {r'$ref': r'#/$defs/nonEmptyText'},
                'answer': {
                  'oneOf': [
                    answerValue,
                    {
                      'type': 'array',
                      'minItems': 1,
                      'maxItems': 1,
                      'items': answerValue,
                    },
                  ],
                  'description': 'Exactly one choice key.',
                },
              },
            ),
            branch(
              QuestionType.fillBlank,
              required: ['content', 'answer'],
              forbidden: ['choices', 'front', 'back', 'questions'],
              extra: {
                'content': {r'$ref': r'#/$defs/nonEmptyText'},
                'answer': {
                  'oneOf': [
                    answerValue,
                    {
                      'type': 'array',
                      'minItems': 1,
                      'maxItems': 1,
                      'items': answerValue,
                    },
                  ],
                },
              },
            ),
            branch(
              QuestionType.cloze,
              required: ['content'],
              forbidden: ['choices', 'answer', 'front', 'back', 'questions'],
              extra: {
                'content': {
                  r'$ref': r'#/$defs/nonEmptyText',
                  'description':
                      'Answers are written inline as {{answer}}. '
                      'At least one non-empty, balanced marker is required '
                      '(validator rule).',
                },
              },
            ),
            branch(
              QuestionType.flashcard,
              required: ['front', 'back'],
              forbidden: ['choices', 'answer', 'questions'],
              extra: {
                'front': {r'$ref': r'#/$defs/nonEmptyText'},
                'back': {r'$ref': r'#/$defs/nonEmptyText'},
              },
            ),
            branch(
              QuestionType.passage,
              required: ['content', 'questions'],
              forbidden: ['choices', 'answer', 'front', 'back'],
              extra: {
                'content': {r'$ref': r'#/$defs/nonEmptyText'},
              },
            ),
          ],
        },
        'passageChild': {
          'allOf': [
            {r'$ref': r'#/$defs/question'},
            {
              'not': {
                'properties': {
                  'type': {'const': QuestionType.passage.protocolValue},
                },
                'required': ['type'],
              },
              'description': 'Passages must not nest.',
            },
          ],
        },
      },
    };
  }

  /// The schema as pretty-printed JSON with a trailing newline, exactly as
  /// committed at [committedPath].
  static String encode() =>
      '${const JsonEncoder.withIndent('  ').convert(build())}\n';
}
