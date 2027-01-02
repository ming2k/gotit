import 'dart:convert';

import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:gotit/data/models/ai_quick_prompt.dart';
import 'package:gotit/data/repositories/settings_repository.dart';
import 'package:gotit/data/security/secret_store.dart';
import 'package:gotit/l10n/l10n.dart';
import 'package:gotit/ui/common/ai_quick_prompt_text.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late SettingsRepository settings;
  const key = SettingsRepository.keyAiQuickPrompts;
  const defaults = [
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
  ];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    settings = SettingsRepository(prefs, InMemorySecretStore());
  });

  test('only explicit overrides replace localized defaults', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final zh = await AppLocalizations.delegate.load(const Locale('zh'));
    final item = const AiQuickPrompt(id: 'mistake')
        .edited(en, label: en.aiActionMistake, prompt: 'Review {response}');
    expect(item.labelText(zh), zh.aiActionMistake);
    expect(item.messageFor(zh, 'A, C'), 'Review A, C');
    expect(item.promptText(zh), 'Review {response}');
    expect(
      const AiQuickPrompt(id: 'explain').messageFor(zh, 'A'),
      zh.aiPromptExplain,
    );
    final custom = AiQuickPrompt.custom(label: 'Literal', prompt: '{response}');
    expect(custom.messageFor(zh, 'A'), '{response}');
  });

  test(
    'ordered edits, hidden actions and custom prompts survive reload',
    () async {
      var changes = 0;
      settings.addListener(() => changes++);
      final prompts = settings.aiQuickPrompts;
      expect(prompts.map((item) => item.id), defaults);
      expect(prompts.every((item) => item.enabled && !item.isCustom), isTrue);
      expect(prefs.containsKey(key), isFalse);

      final custom = AiQuickPrompt.custom(label: '换个例子', prompt: '另举一例。');
      final duplicate = AiQuickPrompt.custom(label: '换个例子', prompt: '另举一例。');
      expect(custom.id, isNot(duplicate.id));
      prompts[0] = const AiQuickPrompt(id: 'explain', label: 'Explain again');
      prompts.insert(0, prompts.removeAt(1).copyWith(enabled: false));
      prompts.insert(1, custom);
      await settings.setAiQuickPrompts(prompts);
      expect(changes, 1);
      final saved = jsonDecode(prefs.getString(key)!) as List;
      expect(saved.first, {'id': 'hint', 'enabled': false});
      expect(saved[2], {
        'id': 'explain',
        'enabled': true,
        'label': 'Explain again',
      });

      await prefs.reload();
      final reopened = SettingsRepository(
        prefs,
        InMemorySecretStore(),
      ).aiQuickPrompts;
      expect(reopened.map((item) => item.id), prompts.map((item) => item.id));
      expect(reopened.first.enabled, isFalse);
      expect(reopened[1].isCustom, isTrue);
      expect(reopened[1].label, '换个例子');
      expect(reopened[1].prompt, '另举一例。');
      expect(reopened[2].label, 'Explain again');
      expect(reopened[2].prompt, isNull);

      await settings.resetAiQuickPrompts();
      expect(changes, 2);
      expect(prefs.containsKey(key), isFalse);
      expect(settings.aiQuickPrompts.map((item) => item.id), defaults);
      expect(settings.aiQuickPrompts.every((item) => item.enabled), isTrue);
    },
  );

  test(
    'invalid preferences recover defaults and salvage valid entries',
    () async {
      await prefs.setBool(key, true);
      expect(settings.aiQuickPrompts.map((item) => item.id), defaults);
      for (final value in ['{invalid', '{}', 'null', '[]']) {
        await prefs.setString(key, value);
        expect(settings.aiQuickPrompts.map((item) => item.id), defaults);
      }
      await prefs.setString(
        key,
        jsonEncode([
          null,
          {'id': 10},
          {'id': 'unknown'},
          {'id': 'custom_missing', 'label': 'No message'},
          {'id': 'hint', 'enabled': false, 'prompt': 42, 'label': ' '},
          {'id': 'hint', 'enabled': true},
        ]),
      );
      final result = settings.aiQuickPrompts;
      expect(result.map((item) => item.id), [
        'hint',
        'explain',
        ...defaults.skip(2),
      ]);
      expect(result.first.enabled, isFalse);
      expect(result.first.prompt, isNull);
      expect(result.first.label, isNull);
    },
  );
}
