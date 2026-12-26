import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/haptic_mode.dart';
import '../../data/repositories/settings_repository.dart';
import '../../domain/services/feedback_service.dart';
import '../../platform/app_capabilities.dart';

extension StudySelection on BuildContext {
  void confirmSelection() {
    if (read<AppCapabilities>().haptics &&
        read<SettingsRepository>().hapticMode == HapticMode.standard) {
      FeedbackService.selectionClick();
    }
  }
}

class StudyHeading extends StatelessWidget {
  const StudyHeading(this.title, {super.key, this.count});
  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            Flexible(
              child: Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: AppShapes.control,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: Text(
                    '$count',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(IntProperty('count', count));
  }
}

class StudyOption<T> {
  const StudyOption({
    required this.key,
    required this.value,
    required this.label,
    this.depth = 0,
  });
  final Key key;
  final T value;
  final String label;
  final int depth;
}

/// Returning the option keeps a nullable "whole book" value distinct from dismissal.
Future<StudyOption<T>?> showStudyPicker<T>(
  BuildContext context, {
  required String title,
  required T? selected,
  required List<StudyOption<T>> options,
}) async {
  final choice = await showModalBottomSheet<StudyOption<T>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheet) {
      final theme = Theme.of(sheet);
      return SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * .72,
          ),
          child: ListView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            itemCount: options.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Semantics(
                  header: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                );
              }
              final option = options[index - 1];
              final active = option.value == selected;
              return Material(
                color: Colors.transparent,
                child: ListTile(
                  key: option.key,
                  minTileHeight: 52,
                  shape: const RoundedRectangleBorder(
                    borderRadius: AppShapes.control,
                  ),
                  selected: active,
                  selectedColor: theme.colorScheme.onPrimaryContainer,
                  selectedTileColor: theme.colorScheme.primaryContainer,
                  contentPadding: EdgeInsetsDirectional.only(
                    start: 12 + option.depth.clamp(0, 5) * 12.0,
                    end: 12,
                  ),
                  title: Text(
                    option.label,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  trailing: active ? const Icon(AppIcons.check) : null,
                  onTap: () => Navigator.pop(sheet, option),
                ),
              );
            },
          ),
        ),
      );
    },
  );
  if (!context.mounted || choice == null || choice.value == selected) {
    return null;
  }
  context.confirmSelection();
  return choice;
}

class StudyChoices<T> extends StatelessWidget {
  const StudyChoices({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final List<StudyOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final minWidth = (options.length == 2 ? 114 : 50) * scale;
        final columns = constraints.maxWidth >= options.length * (minWidth + 6)
            ? options.length
            : options.length == 2
            ? 1
            : 2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              SizedBox(
                width: (constraints.maxWidth - 8 * (columns - 1)) / columns,
                child: Semantics(
                  selected: option.value == selected,
                  inMutuallyExclusiveGroup: true,
                  child: OutlinedButton(
                    key: option.key,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(48, 50),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppShapes.control,
                      ),
                      backgroundColor: option.value == selected
                          ? scheme.primaryContainer
                          : scheme.surface,
                      foregroundColor: option.value == selected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                      side: BorderSide(
                        color: option.value == selected
                            ? scheme.primary
                            : scheme.outlineVariant,
                      ),
                      textStyle: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      animationDuration: duration,
                    ),
                    onPressed: () {
                      if (option.value == selected) return;
                      context.confirmSelection();
                      onChanged(option.value);
                    },
                    child: Text(option.label, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('optionCount', options.length))
      ..add(
        IntProperty(
          'selectedIndex',
          options.indexWhere((o) => o.value == selected),
        ),
      )
      ..add(ObjectFlagProperty<ValueChanged<T>>.has('onChanged', onChanged));
  }
}
