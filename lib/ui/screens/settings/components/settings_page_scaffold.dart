import 'package:flutter/material.dart';

/// Shared scaffold for second-level settings pages.
///
/// Keeps every settings sub-page visually consistent: standard back-navigable
/// app bar, centered max-width constraint for tablet/desktop ergonomics, and
/// identical scroll padding.
class SettingsPageScaffold extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const SettingsPageScaffold({
    super.key,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        scrolledUnderElevation: 0.5,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            children: children,
          ),
        ),
      ),
    );
  }
}
