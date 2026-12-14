import 'dart:convert';

/// Non-secret connection metadata for one AI provider.
///
/// API keys live exclusively in the platform secure store; this model must never
/// gain a credential field or serialize one into preferences.
class AiConnectionProfile {
  final String baseUrl;
  final String protocol;
  final String selectedModel;
  final String projectId;
  final String location;

  /// [AiReasoning] id: `auto`, `low`, `medium`, or `high`.
  final String reasoning;

  const AiConnectionProfile({
    this.baseUrl = '',
    this.protocol = '',
    this.selectedModel = '',
    this.projectId = '',
    this.location = '',
    this.reasoning = 'auto',
  });

  Map<String, dynamic> toMap() {
    return {
      'baseUrl': baseUrl,
      'protocol': protocol,
      'selectedModel': selectedModel,
      'projectId': projectId,
      'location': location,
      'reasoning': reasoning,
    };
  }

  factory AiConnectionProfile.fromMap(Map<String, dynamic> map) {
    return AiConnectionProfile(
      baseUrl: map['baseUrl'] as String? ?? '',
      protocol: map['protocol'] as String? ?? '',
      selectedModel: map['selectedModel'] as String? ?? '',
      projectId: map['projectId'] as String? ?? '',
      location: map['location'] as String? ?? '',
      reasoning:
          map['reasoning'] as String? ??
          legacyReasoning(
            map['thinkingMode'] as String?,
            map['reasoningEffort'] as String?,
          ),
    );
  }

  /// Maps the retired `thinkingMode` switch + `reasoningEffort` pair onto a
  /// single reasoning id. A disabled switch never turned reasoning off (it
  /// only stopped sending a level), so it becomes `auto`.
  static String legacyReasoning(String? thinkingMode, String? effort) {
    if (thinkingMode != 'enabled') return 'auto';
    return const ['low', 'medium', 'high'].contains(effort)
        ? effort!
        : 'medium';
  }

  AiConnectionProfile copyWith({
    String? baseUrl,
    String? protocol,
    String? selectedModel,
    String? projectId,
    String? location,
    String? reasoning,
  }) {
    return AiConnectionProfile(
      baseUrl: baseUrl ?? this.baseUrl,
      protocol: protocol ?? this.protocol,
      selectedModel: selectedModel ?? this.selectedModel,
      projectId: projectId ?? this.projectId,
      location: location ?? this.location,
      reasoning: reasoning ?? this.reasoning,
    );
  }

  static String key(String providerId) => providerId;

  static Map<String, AiConnectionProfile> parseProfilesJson(String jsonStr) {
    if (jsonStr.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(
            k.toString(),
            AiConnectionProfile.fromMap(Map<String, dynamic>.from(v as Map)),
          ),
        );
      }
    } catch (_) {}
    return {};
  }

  static String encodeProfilesJson(Map<String, AiConnectionProfile> profiles) {
    final map = profiles.map((k, v) => MapEntry(k, v.toMap()));
    return jsonEncode(map);
  }
}
