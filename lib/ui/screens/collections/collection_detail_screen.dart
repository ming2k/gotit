import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_keys.dart';
import '../../../data/database/app_database.dart';
import '../../../data/models/collection.dart';
import '../../../data/models/question.dart';
import '../../../data/repositories/book_repository.dart';
import '../../../data/repositories/collection_repository.dart';
import '../../../l10n/l10n.dart';
import '../../../domain/services/package_service.dart';
import '../../../platform/app_paths.dart';
import '../../../platform/file_dialog.dart';
import '../../common/empty_state.dart';
import '../../common/markdown_view.dart';
import '../practice/practice_screen.dart';

class CollectionDetailScreen extends StatefulWidget {
  final int collectionId;

  const CollectionDetailScreen({super.key, required this.collectionId});

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  late final CollectionRepository _collectionRepo;
  late final BookRepository _bookRepo;
  late final PackageService _packageService;
  Collection? _collection;
  List<Question> _questions = [];
  String? _imageBasePath;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    final database = context.read<AppDatabase>();
    final paths = context.read<AppPaths>();
    _collectionRepo = CollectionRepository(database);
    _bookRepo = BookRepository(database);
    _packageService = PackageService(
      paths: paths,
      database: database,
      fileDialog: context.read<FileDialogPort>(),
    );
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final col = await _collectionRepo.getCollectionById(widget.collectionId);
    if (col == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }

    final questions = await _collectionRepo.getQuestionsByCollection(
      widget.collectionId,
    );

    final book = await _bookRepo.getBookById(col.bookId);
    final imageBasePath = book == null
        ? null
        : await _packageService.getPackageImagePath(book.contentHash);

    if (!mounted) return;
    setState(() {
      _collection = col;
      _questions = questions;
      _imageBasePath = imageBasePath;
      _isLoading = false;
    });
  }

  Future<void> _removeQuestion(int questionId) async {
    await _collectionRepo.deleteCollectionItem(widget.collectionId, questionId);
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final col = _collection!;

    return Scaffold(
      appBar: AppBar(title: Text(col.name)),
      body: _questions.isEmpty
          ? EmptyState(
              icon: Icons.bookmark_border_rounded,
              title: context.l10n.collectionIsEmpty,
              message: context.l10n.collectionEmptyMessage,
            )
          : Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  color: theme.colorScheme.surfaceContainerLow,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        context.l10n.questionCount(_questions.length),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      FilledButton.icon(
                        key: AppKeys.collectionDetailPracticeButton,
                        onPressed: () {
                          Navigator.of(context, rootNavigator: true)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) => PracticeScreen(
                                    bookId: col.bookId,
                                    collectionId: col.id,
                                    mode: 'Practice',
                                  ),
                                ),
                              )
                              .then((_) => _loadData());
                        },
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(context.l10n.practiceCollection),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _questions.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final q = _questions[index];

                      return Card(
                        key: AppKeys.collectionQuestionItem(q.id),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    child: Text(
                                      '${index + 1}',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    q.questionType.protocolValue,
                                    style: TextStyle(
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    key: AppKeys.collectionQuestionRemove(q.id),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                    ),
                                    onPressed: () => _removeQuestion(q.id),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              MarkdownView(
                                data: q.content,
                                imageBasePath: _imageBasePath,
                              ),
                              if (q.hasAnswer) ...[
                                const SizedBox(height: 8),
                                Text(
                                  context.l10n.answerLabel(q.answerLabel),
                                  style: TextStyle(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
