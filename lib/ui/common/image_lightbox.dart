import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_keys.dart';
import '../../core/theme/app_icons.dart';
import '../../l10n/app_localizations.dart';

/// Opens a full-screen zoomable preview of [image].
Future<void> showImageLightbox(
  BuildContext context, {
  required Widget image,
  String? caption,
}) {
  return showDialog<void>(
    context: context,
    useSafeArea: false,
    barrierColor: Colors.black87,
    builder: (_) => ImageLightbox(image: image, caption: caption),
  );
}

class ImageLightbox extends StatefulWidget {
  final Widget image;
  final String? caption;

  const ImageLightbox({super.key, required this.image, this.caption});

  @override
  State<ImageLightbox> createState() => _ImageLightboxState();

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(
      FlagProperty(
        'hasCaption',
        value: caption != null && caption!.trim().isNotEmpty,
        ifTrue: 'caption',
      ),
    );
  }
}

class _ImageLightboxState extends State<ImageLightbox> {
  final _controller = TransformationController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    final zoomed = _controller.value.getMaxScaleOnAxis() > 1.05;
    _controller.value = zoomed
        ? Matrix4.identity()
        : Matrix4.diagonal3Values(2.0, 2.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final caption = widget.caption?.trim();
    final closeLabel =
        Localizations.of<AppLocalizations>(context, AppLocalizations)?.close ??
        MaterialLocalizations.of(context).closeButtonTooltip;

    return Dialog.fullscreen(
      key: AppKeys.imageLightbox,
      backgroundColor: Colors.black,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onDoubleTap: _toggleZoom,
                child: InteractiveViewer(
                  transformationController: _controller,
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: widget.image,
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: IconButton(
                key: AppKeys.imageLightboxCloseButton,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(48, 48),
                ),
                tooltip: closeLabel,
                icon: const Icon(AppIcons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            if (caption != null && caption.isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 120),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        caption,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
