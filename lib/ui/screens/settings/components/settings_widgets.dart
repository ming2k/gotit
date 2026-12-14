import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// An iOS-inspired squircle icon container with a tinted semantic background.
class SettingsIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double size;
  final double iconSize;

  const SettingsIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.size = 32.0,
    this.iconSize = 18.0,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8.5),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: color),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DiagnosticsProperty<IconData>('icon', icon))
      ..add(ColorProperty('color', color))
      ..add(
        ColorProperty('backgroundColor', backgroundColor, defaultValue: null),
      )
      ..add(DoubleProperty('size', size))
      ..add(DoubleProperty('iconSize', iconSize));
  }
}

/// A section wrapper with an uppercase category label, the main card container,
/// and an optional full-width footer explanation note (Apple HIG standard).
class SettingsSection extends StatelessWidget {
  final String title;
  final Widget child;
  final Widget? trailing;
  final Widget? footer;
  final String? footerText;

  const SettingsSection({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.footer,
    this.footerText,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 22.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4.0, right: 4.0, bottom: 8.0),
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title.toUpperCase(),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: theme.colorScheme.primary,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (trailing != null) ...[const Spacer(), trailing!],
              ],
            ),
          ),
          child,
          if (footer != null)
            footer!
          else if (footerText != null && footerText!.isNotEmpty)
            SettingsSectionFooter(footerText!),
        ],
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('title', title))
      ..add(StringProperty('footerText', footerText, defaultValue: null))
      ..add(
        FlagProperty(
          'hasTrailing',
          value: trailing != null,
          ifTrue: 'has trailing',
        ),
      )
      ..add(
        FlagProperty('hasFooter', value: footer != null, ifTrue: 'has footer'),
      );
  }
}

/// A clean, full-width explanatory footer placed beneath a grouped settings card.
///
/// Implements the Apple HIG standard: notes that clarify advanced behavior or
/// edge cases are positioned outside the row, utilizing 100% of the viewport
/// width so list items remain un-squeezed, single-line targets.
class SettingsSectionFooter extends StatelessWidget {
  final String text;

  const SettingsSectionFooter(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
          fontSize: 12,
          height: 1.4,
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties.add(StringProperty('text', text));
  }
}

/// A rounded, subtly bordered card container for grouped settings.
class SettingsCard extends StatelessWidget {
  final Widget child;
  final Color? backgroundColor;
  final BorderSide? borderSide;
  final EdgeInsetsGeometry padding;

  const SettingsCard({
    super.key,
    required this.child,
    this.backgroundColor,
    this.borderSide,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final defaultBorder = BorderSide(
      color: theme.colorScheme.outlineVariant.withValues(
        alpha: isDark ? 0.4 : 0.6,
      ),
      width: 0.8,
    );

    return Container(
      decoration: BoxDecoration(
        color:
            backgroundColor ??
            (isDark ? theme.colorScheme.surface : Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.fromBorderSide(borderSide ?? defaultBorder),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.025),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(
        ColorProperty('backgroundColor', backgroundColor, defaultValue: null),
      )
      ..add(
        DiagnosticsProperty<BorderSide>(
          'borderSide',
          borderSide,
          defaultValue: null,
        ),
      )
      ..add(DiagnosticsProperty<EdgeInsetsGeometry>('padding', padding));
  }
}

/// A rhythmic, strictly single-line ListTile for settings items.
class SettingsTile extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;
  final EdgeInsetsGeometry contentPadding;

  const SettingsTile({
    super.key,
    this.leading,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.enabled = true,
    this.contentPadding = const EdgeInsets.symmetric(
      horizontal: 16,
      vertical: 13,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: contentPadding,
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 14)],
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (value != null && value!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    _ValueSlot(
                      rowWidth: constraints.maxWidth,
                      child: Text(
                        value!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  if (trailing != null) ...[
                    const SizedBox(width: 10),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('title', title))
      ..add(StringProperty('value', value, defaultValue: null))
      ..add(
        FlagProperty(
          'enabled',
          value: enabled,
          ifFalse: 'disabled',
          defaultValue: true,
        ),
      )
      ..add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap));
  }
}

/// A rhythmic single-line switch tile.
///
/// Designed with consistent 50–52 dp height. Explanatory text should be placed
/// in the [SettingsSection.footerText] rather than inside the tile to avoid
/// horizontal squeezing and multi-line wrapping.
class SettingsSwitchTile extends StatelessWidget {
  final Widget? leading;
  final String title;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool enabled;

  const SettingsSwitchTile({
    super.key,
    this.leading,
    required this.title,
    required this.value,
    this.onChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return SettingsTile(
      leading: leading,
      title: title,
      enabled: enabled,
      trailing: Transform.scale(
        scale: 0.9,
        child: Switch(value: value, onChanged: enabled ? onChanged : null),
      ),
      onTap: enabled && onChanged != null ? () => onChanged!(!value) : null,
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('title', title))
      ..add(FlagProperty('value', value: value, ifTrue: 'on', ifFalse: 'off'))
      ..add(
        FlagProperty(
          'enabled',
          value: enabled,
          ifFalse: 'disabled',
          defaultValue: true,
        ),
      )
      ..add(ObjectFlagProperty<ValueChanged<bool>>.has('onChanged', onChanged));
  }
}

/// A rhythmic, single-line navigation row that opens a second-level settings screen.
///
/// Layout:
/// `[Leading Badge] [Title (Expanded)] [Value] [Trailing] [Chevron]`
///
/// Value is wrapped in a ConstrainedBox (not Flexible) so that the Chevron is
/// always pinned flush to the card's right boundary without trailing gap anomalies.
class SettingsNavTile extends StatelessWidget {
  final Widget leading;
  final String title;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Upper bound for the right-aligned value; the title keeps the rest.
  final double valueMaxWidth;

  const SettingsNavTile({
    super.key,
    required this.leading,
    required this.title,
    this.value,
    this.trailing,
    this.onTap,
    this.valueMaxWidth = 140,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      button: onTap != null,
      onTap: onTap,
      label: value != null && value!.isNotEmpty ? '$title, $value' : title,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                children: [
                  leading,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  if (value != null && value!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    _ValueSlot(
                      rowWidth: constraints.maxWidth,
                      maxWidth: valueMaxWidth,
                      child: Text(
                        value!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant.withValues(
                      alpha: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(StringProperty('title', title))
      ..add(StringProperty('value', value, defaultValue: null))
      ..add(DoubleProperty('valueMaxWidth', valueMaxWidth))
      ..add(ObjectFlagProperty<VoidCallback>.has('onTap', onTap));
  }
}

/// An inset divider separating settings items cleanly.
class SettingsDivider extends StatelessWidget {
  final double indent;
  final double endIndent;

  const SettingsDivider({super.key, this.indent = 58.0, this.endIndent = 16.0});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Divider(
      height: 1,
      thickness: 0.8,
      indent: indent,
      endIndent: endIndent,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
    );
  }

  @override
  void debugFillProperties(DiagnosticPropertiesBuilder properties) {
    super.debugFillProperties(properties);
    properties
      ..add(DoubleProperty('indent', indent))
      ..add(DoubleProperty('endIndent', endIndent));
  }
}

/// Holds a row's trailing value at its natural width, capped at [maxWidth] and
/// at [rowShare] of the row, so the title (an `Expanded`) keeps the rest and
/// trailing controls stay pinned to the edge. Long values ellipsize instead of
/// overflowing at large text scales or on narrow screens.
class _ValueSlot extends StatelessWidget {
  final double rowWidth;
  final double maxWidth;
  final Widget child;

  static const double rowShare = 0.45;

  const _ValueSlot({
    required this.rowWidth,
    required this.child,
    this.maxWidth = double.infinity,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: math.min(maxWidth, rowWidth * rowShare),
      ),
      child: child,
    );
  }
}
