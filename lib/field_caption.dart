import 'package:flutter/material.dart';

/// Keep labels outside the input border, including at large text scales.
class FieldCaption extends StatelessWidget {
  const FieldCaption({super.key, required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: const Color(0xff284b45), fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Semantics(label: label, child: child),
      ]),
  );
}
