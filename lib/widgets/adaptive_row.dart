import 'package:flutter/material.dart';

/// Keeps desktop rows intact but stacks their content on narrow layouts.
class AdaptiveRow extends StatelessWidget {
  const AdaptiveRow({super.key, required this.children, this.breakpoint = 620,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    this.mainAxisAlignment = MainAxisAlignment.start,
    this.mainAxisSize = MainAxisSize.max});
  final List<Widget> children;
  final double breakpoint;
  final CrossAxisAlignment crossAxisAlignment;
  final MainAxisAlignment mainAxisAlignment;
  final MainAxisSize mainAxisSize;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
    if (constraints.maxWidth >= breakpoint) {
      return Row(crossAxisAlignment: crossAxisAlignment,
        mainAxisAlignment: mainAxisAlignment, mainAxisSize: mainAxisSize, children: children);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min,
      children: [
        for (final child in children)
          if (child is Spacer || (child is SizedBox && child.child == null))
            const SizedBox(height: 8)
          else Padding(padding: const EdgeInsets.only(bottom: 6),
            child: child is Flexible ? child.child : child),
      ]);
  });
}
