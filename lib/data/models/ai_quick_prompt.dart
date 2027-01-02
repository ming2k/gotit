import 'dart:convert';

/// Built-ins retain their localized label and message until edited.
class AiQuickPrompt {
  const AiQuickPrompt({
    required this.id,
    this.enabled = true,
    this.label,
    this.prompt,
  });

  final String id;
  final bool enabled;
  final String? label;
  final String? prompt;

  static const _defaultIds = {
    'explain',
    'hint',
    'simpler',
    'mistake',
    'missed',
    'evidence',
    'why_answer',
    'wrong_options',
    'step_by_step',
    'key_concept',
  };
  static const _customPrefix = 'custom_';
  static int _sequence = 0;

  bool get isCustom => id.startsWith(_customPrefix);

  factory AiQuickPrompt.custom({
    required String label,
    required String prompt,
  }) => AiQuickPrompt(
    id: '$_customPrefix${DateTime.now().microsecondsSinceEpoch}_${_sequence++}',
    label: label.trim(),
    prompt: prompt.trim(),
  );

  AiQuickPrompt copyWith({bool? enabled}) => AiQuickPrompt(
    id: id,
    enabled: enabled ?? this.enabled,
    label: label,
    prompt: prompt,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'enabled': enabled,
    'label': ?label,
    'prompt': ?prompt,
  };

  static List<AiQuickPrompt> decodeList(Object? value) {
    Object? rows;
    if (value is String) {
      try {
        rows = jsonDecode(value);
      } on FormatException {
        // Use the defaults when the stored list cannot be read.
      }
    }
    String? text(Object? v) =>
        v is String && v.trim().isNotEmpty ? v.trim() : null;

    final prompts = <String, AiQuickPrompt>{};
    if (rows is List) {
      for (final row in rows) {
        if (row is! Map) continue;
        final id = row['id'];
        if (id is! String || prompts.containsKey(id)) continue;
        final item = AiQuickPrompt(
          id: id,
          enabled: row['enabled'] != false,
          label: text(row['label']),
          prompt: text(row['prompt']),
        );
        if (item.isCustom) {
          if (item.label == null || item.prompt == null) continue;
        } else if (!_defaultIds.contains(id)) {
          continue;
        }
        prompts[id] = item;
      }
    }
    // Append newly shipped actions without disturbing order or hidden items.
    for (final id in _defaultIds) {
      prompts[id] ??= AiQuickPrompt(id: id);
    }
    return prompts.values.toList();
  }
}
