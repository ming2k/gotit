import 'package:flutter/foundation.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_icons.dart';
import 'settings_widgets.dart';

/// Provider marks from https://opencode.ai/brand and LobeHub Icons (MIT).
/// Trademarks belong to their respective owners.
class ProviderLogo extends StatelessWidget {
  final String providerId;
  final double size;

  const ProviderLogo({super.key, required this.providerId, this.size = 32.0});

  static const _logos = {
    'deepseek': 'deepseek',
    'opencode-go': 'opencode',
    'google-ai-studio': 'aistudio',
    'openai': 'openai',
  };

  static bool hasLogo(String providerId) => _logos.containsKey(providerId);

  @override
  Widget build(BuildContext context) {
    final logo = _logos[providerId];
    if (logo == null) {
      return SettingsIconBadge(
        icon: AppIcons.provider,
        size: size,
        iconSize: size * 0.625,
      );
    }

    final colors = Theme.of(context).colorScheme;
    final asset = providerId == 'opencode-go'
        ? '$logo-${colors.brightness.name}'
        : logo;
    final monochrome =
        providerId == 'openai' || providerId == 'google-ai-studio';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: providerId == 'deepseek'
            ? Color.alphaBlend(const Color(0x1F4D6BFE), colors.surface)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(size * 0.265),
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        'assets/provider_logos/$asset.svg',
        width: size * 0.625,
        height: size * 0.625,
        excludeFromSemantics: true,
        colorFilter: monochrome
            ? ColorFilter.mode(colors.onSurface, BlendMode.srcIn)
            : null,
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('providerId', providerId))
      ..add(DoubleProperty('size', size));
  }
}
