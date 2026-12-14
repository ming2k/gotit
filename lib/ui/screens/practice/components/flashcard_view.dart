import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_keys.dart';
import '../../../../data/models/question.dart';
import '../../../common/markdown_view.dart';
import '../../../../l10n/l10n.dart';

class FlashcardView extends StatefulWidget {
  final Question question;
  final bool revealed;
  final VoidCallback? onReveal;
  final String? imageBasePath;

  const FlashcardView({
    super.key,
    required this.question,
    required this.revealed,
    this.onReveal,
    this.imageBasePath,
  });

  @override
  State<FlashcardView> createState() => _FlashcardViewState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(IntProperty('questionId', question.id))
      ..add(FlagProperty('revealed', value: revealed, ifTrue: 'revealed'))
      ..add(ObjectFlagProperty<VoidCallback>.has('onReveal', onReveal));
  }
}

class _FlashcardViewState extends State<FlashcardView>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _flipped = false;

  @override
  void initState() {
    super.initState();
    _flipped = widget.revealed;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutCubic),
    );

    if (_flipped) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant FlashcardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revealed != _flipped) {
      _flipped = widget.revealed;
      if (_flipped) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    if (_controller.isAnimating) return;
    if (_flipped) {
      _controller.reverse();
      setState(() => _flipped = false);
    } else {
      _controller.forward();
      setState(() => _flipped = true);
      widget.onReveal?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      onTap: _toggleFlip,
      label: _flipped ? context.l10n.tapToFlipBack : context.l10n.tapToFlip,
      excludeSemantics: true,
      child: GestureDetector(
        key: AppKeys.flashcardCard,
        onTap: _toggleFlip,
        child: AnimatedBuilder(
          animation: _animation,
          builder: (context, child) {
            final angle = _animation.value * math.pi;
            final isUnder = angle > (math.pi / 2);

            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.001)
                ..rotateY(angle),
              child: isUnder
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()..rotateY(math.pi),
                      child: _buildCardFace(
                        context,
                        isFront: false,
                        content: widget.question.displayBack,
                        badgeText: context.l10n.answerBack,
                      ),
                    )
                  : _buildCardFace(
                      context,
                      isFront: true,
                      content: widget.question.displayFront,
                      badgeText: context.l10n.questionFront,
                    ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCardFace(
    BuildContext context, {
    required bool isFront,
    required String content,
    required String badgeText,
  }) {
    final theme = Theme.of(context);

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 220),
      decoration: BoxDecoration(
        color: isFront
            ? theme.colorScheme.surface
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.8),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isFront
                        ? theme.colorScheme.primary.withValues(alpha: 0.12)
                        : theme.colorScheme.tertiary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    badgeText,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isFront
                          ? theme.colorScheme.primary
                          : theme.colorScheme.tertiary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.flip_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Center(
            child: MarkdownView(
              data: content,
              selectable: false,
              imageBasePath: widget.imageBasePath,
              style: theme.textTheme.titleMedium?.copyWith(
                fontSize: 18,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.center,
            child: Text(
              isFront ? context.l10n.tapToFlip : context.l10n.tapToFlipBack,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
