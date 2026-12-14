import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'settings_widgets.dart';

/// Brand mark for an AI provider, sized to match [SettingsIconBadge].
///
/// Marks are rasterized from the Estuary console's provider-logo collection
/// (`apps/console/static/provider-logos`, LobeHub Icons / Wikimedia Commons
/// sources) into resolution-aware PNGs under `assets/provider_logos/`. They
/// are PNG rather than SVG because the Gemini mark relies on SVG blur filters
/// that Flutter's vector renderers do not support. These marks are trademarks
/// of their respective owners and only identify the upstream provider.
///
/// Providers without a known mark (relays such as OpenCode Go and custom
/// gateways) fall back to the generic hub badge.
class ProviderLogo extends StatelessWidget {
  final String providerId;
  final double size;

  const ProviderLogo({super.key, required this.providerId, this.size = 32.0});

  static const _basePath = 'assets/provider_logos';

  static const Map<String, _LogoSpec> _logos = {
    // The Estuary mark is a complete app-icon tile, so it fills the badge.
    'estuary': _LogoSpec('estuary', fillsTile: true),
    'deepseek': _LogoSpec('deepseek'),
    'google-ai-studio': _LogoSpec('gemini'),
    // Monochrome black mark; tinted to the foreground so it survives dark mode.
    'openai': _LogoSpec('openai', monochrome: true),
  };

  /// Whether [providerId] has a dedicated brand mark.
  static bool hasLogo(String providerId) => _logos.containsKey(providerId);

  @override
  Widget build(BuildContext context) {
    final spec = _logos[providerId];
    if (spec == null) {
      return SettingsIconBadge(
        icon: Icons.hub_rounded,
        color: const Color(0xFF007AFF),
        size: size,
        iconSize: size * 0.5625,
      );
    }

    final theme = Theme.of(context);
    final radius = BorderRadius.circular(size * 0.265);
    final asset = '$_basePath/${spec.file}.png';

    if (spec.fillsTile) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.asset(asset, width: size, height: size),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: radius,
      ),
      alignment: Alignment.center,
      child: Image.asset(
        asset,
        width: size * 0.625,
        height: size * 0.625,
        color: spec.monochrome ? theme.colorScheme.onSurface : null,
        colorBlendMode: spec.monochrome ? BlendMode.srcIn : null,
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

class _LogoSpec {
  final String file;
  final bool monochrome;
  final bool fillsTile;

  const _LogoSpec(this.file, {this.monochrome = false, this.fillsTile = false});
}
