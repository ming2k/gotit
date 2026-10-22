import 'package:flutter/material.dart';
import '../../../core/constants/app_keys.dart';
import '../../../data/models/collection.dart';
import '../../../data/repositories/collection_repository.dart';
import '../../common/confirmation_dialog.dart';
import '../../common/empty_state.dart';
import 'collection_detail_screen.dart';

class CollectionsScreen extends StatefulWidget {
  final CollectionRepository collectionRepository;

  const CollectionsScreen({
    super.key,
    required this.collectionRepository,
  });

  @override
  State<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends State<CollectionsScreen> {
  List<CollectionSummary> _summaries = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final summaries = await widget.collectionRepository.getAllCollectionSummaries();
    if (!mounted) return;
    setState(() {
      _summaries = summaries;
      _isLoading = false;
    });
  }

  Future<void> _deleteCollection(Collection col) async {
    final confirmed = await ConfirmationDialog.show(
      context: context,
      title: 'Delete Collection',
      message: 'Are you sure you want to delete "${col.name}"?',
      confirmText: 'Delete',
      isDestructive: true,
    );

    if (confirmed) {
      await widget.collectionRepository.deleteCollection(col.id);
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Collections')),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: _summaries.isEmpty
            ? const EmptyState(
                icon: Icons.bookmarks_rounded,
                title: 'No collections yet',
                message: 'Create collections from question bank details or while practicing.',
              )
            : ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                itemCount: _summaries.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final item = _summaries[index];
                  final col = item.collection;

                  return Card(
                    key: AppKeys.collectionItem(col.id),
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.bookmark_rounded,
                          color: theme.colorScheme.primary,
                          size: 22,
                        ),
                      ),
                      title: Text(
                        col.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${item.itemCount} items',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      trailing: IconButton(
                        key: AppKeys.collectionDeleteButton(col.id),
                        icon: const Icon(Icons.delete_outline_rounded, size: 20),
                        onPressed: () => _deleteCollection(col),
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => CollectionDetailScreen(collectionId: col.id),
                          ),
                        ).then((_) => _loadData());
                      },
                    ),
                  );
                },
              ),
      ),
    );
  }
}
