import '../model/cloze_template.dart';
import '../model/parsed_package.dart';
import '../model/question_choice.dart';
import '../model/question_type.dart';
import '../spec.dart';
import 'import_issue.dart';

/// Parses and strictly validates the `data.json` of an `.ezp` package
/// (format version [EzpSpec.version]).
///
/// Every deviation is collected as an [ImportIssue] with a precise JSON path.
/// If any issue exists, parsing fails with a [PackageFormatException] and
/// nothing downstream ever sees a partially-parsed package.
class PackageValidator {
  /// Alias of [EzpSpec.formatName].
  static const String formatName = EzpSpec.formatName;

  /// Alias of [EzpSpec.version].
  static const int version = EzpSpec.version;

  /// Alias of [EzpSpec.maxNodeDepth].
  static const int maxNodeDepth = EzpSpec.maxNodeDepth;

  /// Parses [raw] (the decoded `data.json` object) into a [ParsedPackage].
  ///
  /// Throws a [PackageFormatException] listing every issue found when the
  /// manifest is invalid or contains no answerable question.
  static ParsedPackage parse(Map<String, dynamic> raw) {
    final issues = <ImportIssue>[];
    final package = _parseRoot(raw, issues);
    if (issues.isNotEmpty) throw PackageFormatException(issues);
    if (package.totalQuestions == 0) {
      throw const PackageFormatException([
        ImportIssue('', 'Package contains no answerable questions.'),
      ]);
    }
    return package;
  }

  // ── Root ──────────────────────────────────────────────────────────────

  static ParsedPackage _parseRoot(
    Map<String, dynamic> raw,
    List<ImportIssue> issues,
  ) {
    _rejectUnknownKeys(raw, EzpSpec.rootKeys, '', issues);

    final format = _string(raw, 'format', '', issues);
    if (format == null) {
      issues.add(
        const ImportIssue('format', 'Missing required field "format".'),
      );
    } else if (format != formatName) {
      issues.add(
        ImportIssue(
          'format',
          'Unsupported format "$format". Expected "$formatName".',
        ),
      );
    }

    final rawVersion = raw['version'];
    if (rawVersion == null) {
      issues.add(
        const ImportIssue('version', 'Missing required field "version".'),
      );
    } else if (rawVersion is! int) {
      issues.add(
        ImportIssue(
          'version',
          'Expected an integer, got ${rawVersion.runtimeType}.',
        ),
      );
    } else if (rawVersion != version) {
      issues.add(
        ImportIssue(
          'version',
          'Unsupported package version $rawVersion. This build imports version $version only.',
        ),
      );
    }

    final name = _string(raw, 'name', '', issues)?.trim() ?? '';
    if (name.isEmpty) {
      issues.add(const ImportIssue('name', 'Missing required field "name".'));
    }

    final description = _string(raw, 'description', '', issues);

    final nodes = <ParsedNode>[];
    final rawNodes = raw['nodes'];
    if (rawNodes == null) {
      issues.add(const ImportIssue('nodes', 'Missing required field "nodes".'));
    } else if (rawNodes is! List) {
      issues.add(
        ImportIssue('nodes', 'Expected a list, got ${rawNodes.runtimeType}.'),
      );
    } else if (rawNodes.isEmpty) {
      issues.add(
        const ImportIssue('nodes', 'A package must contain at least one node.'),
      );
    } else {
      for (var i = 0; i < rawNodes.length; i++) {
        nodes.add(_parseNode(rawNodes[i], 'nodes[$i]', 0, issues));
      }
    }

    return ParsedPackage(name: name, description: description, nodes: nodes);
  }

  // ── Node ──────────────────────────────────────────────────────────────

  static ParsedNode _parseNode(
    dynamic raw,
    String path,
    int depth,
    List<ImportIssue> issues,
  ) {
    if (raw is! Map) {
      issues.add(
        ImportIssue(path, 'Expected an object, got ${raw.runtimeType}.'),
      );
      return const ParsedNode();
    }
    final map = Map<String, dynamic>.from(raw);
    _rejectUnknownKeys(map, EzpSpec.nodeKeys, path, issues);

    if (depth > maxNodeDepth) {
      issues.add(
        ImportIssue(path, 'Maximum node depth ($maxNodeDepth) exceeded.'),
      );
      return const ParsedNode();
    }

    final title = _string(map, 'title', path, issues);

    final questions = <ParsedQuestion>[];
    final rawQuestions = map['questions'];
    if (rawQuestions != null) {
      if (rawQuestions is! List) {
        issues.add(
          ImportIssue(
            '$path.questions',
            'Expected a list, got ${rawQuestions.runtimeType}.',
          ),
        );
      } else {
        for (var i = 0; i < rawQuestions.length; i++) {
          questions.add(
            _parseQuestion(rawQuestions[i], '$path.questions[$i]', issues),
          );
        }
      }
    }

    final children = <ParsedNode>[];
    final rawChildren = map['children'];
    if (rawChildren != null) {
      if (rawChildren is! List) {
        issues.add(
          ImportIssue(
            '$path.children',
            'Expected a list, got ${rawChildren.runtimeType}.',
          ),
        );
      } else {
        for (var i = 0; i < rawChildren.length; i++) {
          children.add(
            _parseNode(rawChildren[i], '$path.children[$i]', depth + 1, issues),
          );
        }
      }
    }

    return ParsedNode(title: title, questions: questions, children: children);
  }

  // ── Question ──────────────────────────────────────────────────────────

  static ParsedQuestion _parseQuestion(
    dynamic raw,
    String path,
    List<ImportIssue> issues,
  ) {
    if (raw is! Map) {
      issues.add(
        ImportIssue(path, 'Expected an object, got ${raw.runtimeType}.'),
      );
      return const ParsedQuestion(type: QuestionType.unknown);
    }
    final map = Map<String, dynamic>.from(raw);
    _rejectUnknownKeys(map, EzpSpec.questionKeys, path, issues);

    final type = _resolveType(map, path, issues);
    final content = _string(map, 'content', path, issues) ?? '';
    final explanation = _string(map, 'explanation', path, issues) ?? '';
    final front = _string(map, 'front', path, issues);
    final back = _string(map, 'back', path, issues);
    final format =
        _string(map, 'format', path, issues) ?? EzpSpec.defaultContentFormat;
    final choices = _parseChoices(map['choices'], path, issues);
    final answers = _parseAnswer(map, path, issues);
    final childQuestions = _parseChildren(map['questions'], path, issues);

    void forbid(String key) {
      if (map.containsKey(key)) {
        issues.add(
          ImportIssue(
            '$path.$key',
            'Field "$key" is not allowed for type "${type.protocolValue}".',
          ),
        );
      }
    }

    void requireContent() {
      if (content.trim().isEmpty) {
        issues.add(
          ImportIssue(
            '$path.content',
            'Field "content" is required for type "${type.protocolValue}".',
          ),
        );
      }
    }

    switch (type) {
      case QuestionType.multipleChoice:
      case QuestionType.trueFalse:
        forbid('front');
        forbid('back');
        forbid('questions');
        requireContent();
        if (!map.containsKey('choices') || choices.isEmpty) {
          issues.add(
            ImportIssue(
              '$path.choices',
              'At least one choice is required for type "${type.protocolValue}".',
            ),
          );
        }
        if (answers.isEmpty) {
          issues.add(
            ImportIssue(
              '$path.answer',
              'Field "answer" is required for type "${type.protocolValue}".',
            ),
          );
        } else {
          if (type == QuestionType.trueFalse && answers.length != 1) {
            issues.add(
              ImportIssue(
                '$path.answer',
                'Type "true_false" accepts exactly one answer.',
              ),
            );
          }
          final keys = choices.map((c) => c.key.toLowerCase()).toSet();
          final seen = <String>{};
          for (final a in answers) {
            if (!keys.contains(a.toLowerCase())) {
              issues.add(
                ImportIssue(
                  '$path.answer',
                  'Answer "$a" does not match any choice key.',
                ),
              );
            }
            if (!seen.add(a.toLowerCase())) {
              issues.add(
                ImportIssue('$path.answer', 'Answer "$a" is listed twice.'),
              );
            }
          }
        }
        break;

      case QuestionType.fillBlank:
        forbid('choices');
        forbid('front');
        forbid('back');
        forbid('questions');
        requireContent();
        if (answers.isEmpty) {
          issues.add(
            ImportIssue(
              '$path.answer',
              'Field "answer" is required for type "fill_blank".',
            ),
          );
        } else if (answers.length != 1) {
          issues.add(
            ImportIssue(
              '$path.answer',
              'Type "fill_blank" accepts exactly one answer.',
            ),
          );
        }
        break;

      case QuestionType.cloze:
        forbid('choices');
        forbid('front');
        forbid('back');
        forbid('questions');
        requireContent();
        if (map.containsKey('answer')) {
          issues.add(
            ImportIssue(
              '$path.answer',
              'Type "cloze" derives answers from {{...}} markers; the "answer" field must be omitted.',
            ),
          );
        }
        final template = ClozeTemplate.parse(content);
        if (ClozeTemplate.openMarkerCount(content) != template.blankCount) {
          issues.add(
            ImportIssue(
              '$path.content',
              'Unbalanced "{{" marker in cloze content.',
            ),
          );
        } else if (template.blankCount == 0) {
          issues.add(
            ImportIssue(
              '$path.content',
              'Cloze content must contain at least one {{blank}}.',
            ),
          );
        } else if (!template.isDefined) {
          issues.add(
            ImportIssue('$path.content', 'Cloze blanks must not be empty.'),
          );
        }
        return ParsedQuestion(
          type: type,
          content: content,
          answer: template.answers,
          explanation: explanation,
          format: format,
        );

      case QuestionType.flashcard:
        forbid('choices');
        forbid('answer');
        forbid('questions');
        if ((front ?? '').trim().isEmpty) {
          issues.add(
            ImportIssue(
              '$path.front',
              'Field "front" is required for type "flashcard".',
            ),
          );
        }
        if ((back ?? '').trim().isEmpty) {
          issues.add(
            ImportIssue(
              '$path.back',
              'Field "back" is required for type "flashcard".',
            ),
          );
        }
        break;

      case QuestionType.passage:
        forbid('choices');
        forbid('answer');
        forbid('front');
        forbid('back');
        requireContent();
        if (childQuestions.isEmpty) {
          issues.add(
            ImportIssue(
              '$path.questions',
              'Type "passage" requires at least one nested question.',
            ),
          );
        } else if (childQuestions.any((c) => c.type == QuestionType.passage)) {
          issues.add(
            ImportIssue(
              '$path.questions',
              'A passage must not contain nested passages.',
            ),
          );
        }
        return ParsedQuestion(
          type: type,
          content: content,
          explanation: explanation,
          format: format,
          children: childQuestions,
        );

      case QuestionType.unknown:
        // Type resolution already recorded an issue.
        break;
    }

    return ParsedQuestion(
      type: type,
      content: content,
      choices: choices,
      answer: answers,
      explanation: explanation,
      front: front,
      back: back,
      format: format,
    );
  }

  static QuestionType _resolveType(
    Map<String, dynamic> map,
    String path,
    List<ImportIssue> issues,
  ) {
    final rawType = map['type'];
    if (rawType == null) {
      issues.add(ImportIssue('$path.type', 'Missing required field "type".'));
      return QuestionType.unknown;
    }
    if (rawType is! String || rawType.trim().isEmpty) {
      issues.add(
        ImportIssue('$path.type', 'Field "type" must be a non-empty string.'),
      );
      return QuestionType.unknown;
    }
    final type = QuestionType.fromProtocol(rawType);
    if (type == QuestionType.unknown) {
      issues.add(
        ImportIssue('$path.type', 'Unknown question type "$rawType".'),
      );
    }
    return type;
  }

  static List<QuestionChoice> _parseChoices(
    dynamic raw,
    String path,
    List<ImportIssue> issues,
  ) {
    final result = <QuestionChoice>[];
    if (raw == null) return result;
    if (raw is! List) {
      issues.add(
        ImportIssue(
          '$path.choices',
          'Expected a list, got ${raw.runtimeType}.',
        ),
      );
      return result;
    }
    final seenKeys = <String>{};
    for (var i = 0; i < raw.length; i++) {
      final choicePath = '$path.choices[$i]';
      final item = raw[i];
      if (item is! Map) {
        issues.add(
          ImportIssue(
            choicePath,
            'Expected an object, got ${item.runtimeType}.',
          ),
        );
        continue;
      }
      final map = Map<String, dynamic>.from(item);
      _rejectUnknownKeys(map, EzpSpec.choiceKeys, choicePath, issues);
      final key = _string(map, 'key', choicePath, issues)?.trim() ?? '';
      if (key.isEmpty) {
        issues.add(
          ImportIssue('$choicePath.key', 'Missing required field "key".'),
        );
        continue;
      }
      if (!seenKeys.add(key.toLowerCase())) {
        issues.add(
          ImportIssue('$choicePath.key', 'Duplicate choice key "$key".'),
        );
      }
      result.add(
        QuestionChoice(
          key: key,
          content: _string(map, 'content', choicePath, issues) ?? '',
          format:
              _string(map, 'format', choicePath, issues) ??
              EzpSpec.defaultContentFormat,
        ),
      );
    }
    return result;
  }

  static List<String> _parseAnswer(
    Map<String, dynamic> map,
    String path,
    List<ImportIssue> issues,
  ) {
    if (!map.containsKey('answer')) return const [];
    final raw = map['answer'];

    String normalize(dynamic v, String at) {
      if (v is String) return v.trim();
      if (v is num || v is bool) return v.toString();
      issues.add(
        ImportIssue(at, 'Answer values must be strings, got ${v.runtimeType}.'),
      );
      return '';
    }

    if (raw is List) {
      final result = <String>[];
      for (var i = 0; i < raw.length; i++) {
        final value = normalize(raw[i], '$path.answer[$i]');
        if (value.isEmpty) {
          issues.add(
            ImportIssue('$path.answer[$i]', 'Answer values must not be empty.'),
          );
        } else {
          result.add(value);
        }
      }
      if (raw.isEmpty) {
        issues.add(
          ImportIssue(
            '$path.answer',
            'Field "answer" must not be an empty list.',
          ),
        );
      }
      return result;
    }

    final single = normalize(raw, '$path.answer');
    if (single.isEmpty) {
      issues.add(
        ImportIssue('$path.answer', 'Field "answer" must not be empty.'),
      );
      return const [];
    }
    return [single];
  }

  static List<ParsedQuestion> _parseChildren(
    dynamic raw,
    String path,
    List<ImportIssue> issues,
  ) {
    final result = <ParsedQuestion>[];
    if (raw == null) return result;
    if (raw is! List) {
      issues.add(
        ImportIssue(
          '$path.questions',
          'Expected a list, got ${raw.runtimeType}.',
        ),
      );
      return result;
    }
    for (var i = 0; i < raw.length; i++) {
      result.add(_parseQuestion(raw[i], '$path.questions[$i]', issues));
    }
    return result;
  }

  // ── Helpers ───────────────────────────────────────────────────────────

  static void _rejectUnknownKeys(
    Map<String, dynamic> map,
    Set<String> allowed,
    String path,
    List<ImportIssue> issues,
  ) {
    for (final key in map.keys) {
      if (!allowed.contains(key)) {
        issues.add(
          ImportIssue(
            path.isEmpty ? key : '$path.$key',
            'Unknown field "$key".',
          ),
        );
      }
    }
  }

  static String? _string(
    Map<String, dynamic> map,
    String key,
    String path,
    List<ImportIssue> issues,
  ) {
    if (!map.containsKey(key)) return null;
    final value = map[key];
    if (value == null) return null;
    if (value is String) return value;
    issues.add(
      ImportIssue(
        path.isEmpty ? key : '$path.$key',
        'Expected a string, got ${value.runtimeType}.',
      ),
    );
    return null;
  }
}
