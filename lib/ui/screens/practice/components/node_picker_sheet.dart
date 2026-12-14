import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/node.dart';
import '../../../../l10n/l10n.dart';

class NodePickerSheet extends StatelessWidget {
  final List<Node> nodes;
  final String currentPartitionId;
  final void Function(String nodeId) onNodeSelected;

  const NodePickerSheet({
    super.key,
    required this.nodes,
    required this.currentPartitionId,
    required this.onNodeSelected,
  });

  List<Node> _flatten(List<Node> list, [int depth = 0]) {
    final result = <Node>[];
    for (final n in list) {
      result.add(n.copyWith(depth: depth));
      result.addAll(_flatten(n.children, depth + 1));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final flatNodes = _flatten(nodes);

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.3,
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.selectChapter,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    key: AppKeys.nodePickerCloseButton,
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollController,
                children: [
                  ListTile(
                    key: AppKeys.nodePickerAllTile,
                    title: Text(context.l10n.allQuestions),
                    trailing: currentPartitionId == 'all'
                        ? Icon(
                            Icons.check_rounded,
                            color: theme.colorScheme.primary,
                          )
                        : null,
                    onTap: () {
                      onNodeSelected('all');
                      Navigator.of(context).pop();
                    },
                  ),
                  const Divider(height: 1),
                  for (final node in flatNodes) ...[
                    ListTile(
                      key: AppKeys.nodePickerItem(node.id),
                      contentPadding: EdgeInsets.only(
                        left: 16.0 + (node.depth * 16.0),
                        right: 16.0,
                      ),
                      title: Text(
                        node.displayTitle,
                        style: TextStyle(
                          fontWeight: node.depth == 0
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      subtitle: Text(
                        context.l10n.questionCount(node.questionCount),
                      ),
                      trailing: currentPartitionId == node.id
                          ? Icon(
                              Icons.check_rounded,
                              color: theme.colorScheme.primary,
                            )
                          : null,
                      onTap: () {
                        onNodeSelected(node.id);
                        Navigator.of(context).pop();
                      },
                    ),
                    const Divider(height: 1),
                  ],
                ],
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
      ..add(IntProperty('nodeCount', nodes.length))
      ..add(StringProperty('currentPartitionId', currentPartitionId));
  }
}
