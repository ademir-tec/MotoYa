import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The app bar's back arrow, shown even when the screen was opened
/// directly (a notification or a shortcut): then it goes to [fallback].
class BackArrow extends StatelessWidget {
  const BackArrow({super.key, required this.fallback});

  final String fallback;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back),
    tooltip: 'Volver',
    onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
  );
}
