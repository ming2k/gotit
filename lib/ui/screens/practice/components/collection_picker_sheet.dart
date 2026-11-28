import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/collection.dart';
import '../../../../l10n/l10n.dart';

class CollectionPickerSheet extends StatefulWidget {
  final List<Collection> collections;
  final Set<int> questionCollectionIds;
  final void Function(int collectionId) onToggleCollection;
  final void Function(String name) onCreateCollection;
  final void Function(int collectionId) onDeleteCollection;

  const CollectionPickerSheet({
    super.key,
    required this.collections,
    required this.questionCollectionIds,
    required this.onToggleCollection,
    required this.onCreateCollection,
    required this.onDeleteCollection,
  });

  @override
  State<CollectionPickerSheet> createState() => _CollectionPickerSheetState();
}

class _CollectionPickerSheetState extends State<CollectionPickerSheet> {
  final TextEditingController _nameController = TextEditingController();
  bool _isCreating = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submitCreate() {
    final name = _nameController.text.trim();
    if (name.isNotEmpty) {
      widget.onCreateCollection(name);
      _nameController.clear();
      setState(() => _isCreating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize: 0.35,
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
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    context.l10n.collections,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    key: AppKeys.collectionPickerToggleCreate,
                    icon: Icon(
                      _isCreating ? Icons.close_rounded : Icons.add_rounded,
                    ),
                    onPressed: () {
                      setState(() => _isCreating = !_isCreating);
                    },
                  ),
                ],
              ),
            ),
            if (_isCreating)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: AppKeys.collectionPickerNameField,
                        controller: _nameController,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: context.l10n.newCollectionName,
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _submitCreate(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: AppKeys.collectionPickerCreateButton,
                      onPressed: _submitCreate,
                      child: Text(context.l10n.add),
                    ),
                  ],
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: widget.collections.isEmpty
                  ? Center(
                      child: Text(
                        context.l10n.noCollectionsCreate,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      itemCount: widget.collections.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final col = widget.collections[index];
                        final isIn = widget.questionCollectionIds.contains(
                          col.id,
                        );

                        return ListTile(
                          key: AppKeys.collectionPickerItem(col.id),
                          title: Text(col.name),
                          leading: Icon(
                            isIn
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: isIn
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          trailing: IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                            ),
                            onPressed: () => widget.onDeleteCollection(col.id),
                          ),
                          onTap: () => widget.onToggleCollection(col.id),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
