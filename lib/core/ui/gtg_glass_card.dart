import 'package:flutter/material.dart';

import 'gtg_ui.dart';

class GtgGlassCard extends StatelessWidget {
  const GtgGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius,
    this.showGlow = false,
    this.glowColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius? borderRadius;
  final bool showGlow;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final radius = borderRadius ?? BorderRadius.circular(GtgUi.cardRadius + 8);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: radius,
        border: Border.all(color: colorScheme.outline, width: 1),
      ),
      child: child,
    );
  }
}
