import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../core/theme/app_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/models/ai_quick_prompt.dart';
import '../../../../data/repositories/settings_repository.dart';
import '../../../../l10n/l10n.dart';
import '../../../common/ai_quick_prompt_text.dart';
import '../../../common/confirmation_dialog.dart';

Future<void> openAiQuickPrompts(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const _QuickPrompts()));

class _QuickPrompts extends StatelessWidget {
  const _QuickPrompts();

  Future<void> _reset(BuildContext context) async {
    final strings = context.l10n;
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: strings.aiQuickPromptResetTitle,
      message: strings.aiQuickPromptResetMessage,
      confirmText: strings.reset,
      isDestructive: true,
    );
    if (confirmed && context.mounted) {
      await context.read<SettingsRepository>().resetAiQuickPrompts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final theme = Theme.of(context);
    final settings = context.watch<SettingsRepository>();
    final prompts = settings.aiQuickPrompts;

    void edit([AiQuickPrompt? item]) {
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => _PromptEditor(item)));
    }

    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(strings.aiQuickPrompts),
        ),
        actions: [
          TextButton(
            key: AppKeys.aiQuickPromptAdd,
            onPressed: edit,
            child: Text(strings.add),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              buildDefaultDragHandles: false,
              header: Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
                child: Text(
                  strings.aiQuickPromptsHelp,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              itemCount: prompts.length,
              onReorderItem: (from, to) {
                final reordered = settings.aiQuickPrompts;
                reordered.insert(to, reordered.removeAt(from));
                settings.setAiQuickPrompts(reordered);
              },
              itemBuilder: (context, index) {
                final item = prompts[index];
                final label = item.labelText(strings);
                return Material(
                  key: AppKeys.aiQuickPromptItem(item.id),
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.vertical(
                    top: index == 0 ? AppShapes.card.topLeft : Radius.zero,
                    bottom: index == prompts.length - 1
                        ? AppShapes.card.bottomLeft
                        : Radius.zero,
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsetsDirectional.only(end: 12),
                    horizontalTitleGap: 8,
                    leading: ReorderableDragStartListener(
                      key: AppKeys.aiQuickPromptDrag(item.id),
                      index: index,
                      child: const SizedBox.square(
                        dimension: 48,
                        child: ColoredBox(
                          color: Colors.transparent,
                          child: Icon(AppIcons.dragHandle),
                        ),
                      ),
                    ),
                    title: Text(label),
                    onTap: () => edit(item),
                    trailing: Semantics(
                      label: label,
                      child: Switch(
                        key: AppKeys.aiQuickPromptToggle(item.id),
                        value: item.enabled,
                        onChanged: (value) {
                          final updated = settings.aiQuickPrompts;
                          updated[index] = item.copyWith(enabled: value);
                          settings.setAiQuickPrompts(updated);
                        },
                      ),
                    ),
                  ),
                );
              },
              footer: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextButton(
                  key: AppKeys.aiQuickPromptReset,
                  onPressed: () => _reset(context),
                  child: Text(strings.reset),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PromptEditor extends StatefulWidget {
  const _PromptEditor(this.item);

  final AiQuickPrompt? item;

  @override
  State<_PromptEditor> createState() => _PromptEditorState();
}

class _PromptEditorState extends State<_PromptEditor> {
  String? _label;
  String? _message;

  Future<void> _delete() async {
    final strings = context.l10n;
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: strings.confirmDeletion,
      message: strings.aiQuickPromptDeleteMessage,
      confirmText: strings.delete,
      isDestructive: true,
    );
    if (mounted && confirmed) await _save(null);
  }

  Future<void> _save(AiQuickPrompt? replacement) async {
    final settings = context.read<SettingsRepository>();
    final prompts = settings.aiQuickPrompts;
    final id = widget.item?.id;
    if (id == null) {
      prompts.add(replacement!);
    } else if (replacement == null) {
      prompts.removeWhere((item) => item.id == id);
    } else {
      prompts[prompts.indexWhere((item) => item.id == id)] = replacement;
    }
    await settings.setAiQuickPrompts(prompts);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final item = widget.item;
    final label = _label ?? item?.labelText(strings) ?? '';
    final message = _message ?? item?.promptText(strings) ?? '';
    final canSave = label.trim().isNotEmpty && message.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: AppKeys.aiQuickPromptCancel,
          tooltip: strings.cancel,
          icon: const Icon(AppIcons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            item == null ? strings.aiQuickPromptAdd : strings.aiQuickPromptEdit,
          ),
        ),
        actions: [
          TextButton(
            key: AppKeys.aiQuickPromptSave,
            onPressed: !canSave
                ? null
                : () => _save(
                    item?.edited(strings, label: label, prompt: message) ??
                        AiQuickPrompt.custom(label: label, prompt: message),
                  ),
            child: Text(strings.aiQuickPromptSave),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextFormField(
                  key: AppKeys.aiQuickPromptLabel,
                  initialValue: label,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: strings.aiQuickPromptLabel,
                  ),
                  onChanged: (value) => setState(() => _label = value),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  key: AppKeys.aiQuickPromptMessage,
                  initialValue: message,
                  minLines: 4,
                  maxLines: null,
                  decoration: InputDecoration(
                    alignLabelWithHint: true,
                    labelText: strings.aiQuickPromptMessage,
                    helperText: item?.supportsResponse == true
                        ? strings.aiQuickPromptResponseHint(
                            AiQuickPromptText.responseToken,
                          )
                        : null,
                    helperMaxLines: 6,
                  ),
                  onChanged: (value) => setState(() => _message = value),
                ),
                if (item?.isCustom == true)
                  TextButton(
                    key: AppKeys.aiQuickPromptDelete,
                    onPressed: _delete,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    child: Text(strings.delete),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
