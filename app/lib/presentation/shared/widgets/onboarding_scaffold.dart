import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/shared/widgets/brand_logo.dart';

/// Common layout for the first-run screens: back button and logo on top,

/// scrollable content, and one primary action pinned to the bottom.

class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    super.key,

    required this.children,

    required this.action,

    this.step,

    this.totalSteps = 3,

    this.showBack = true,

    this.showLogo = true,
  });

  final List<Widget> children;

  final Widget action;

  final int? step;

  final int totalSteps;

  final bool showBack;

  final bool showLogo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,

        leading: showBack && context.canPop()
            ? IconButton(
                icon: const Icon(Icons.arrow_back),

                tooltip: 'Volver',

                onPressed: () => context.pop(),
              )
            : null,

        title: showLogo ? const BrandLogo(size: 36) : null,
      ),

      body: SafeArea(
        top: false,

        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),

                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,

                  children: [
                    if (step != null) ...[
                      StepProgress(step: step!, total: totalSteps),

                      const SizedBox(height: 20),
                    ],

                    ...children,
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),

              child: action,
            ),
          ],
        ),
      ),
    );
  }
}

class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, required this.total});

  final int step;

  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 1; i <= total; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),

            width: i <= step ? 28 : 8,

            height: 8,

            decoration: BoxDecoration(
              color: i <= step ? AppColors.action : AppColors.border,

              borderRadius: BorderRadius.circular(4),
            ),
          ),

          const SizedBox(width: 6),
        ],

        const Spacer(),

        Text(
          'PASO $step DE $total',

          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}
