import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/presentation/features/onboarding/onboarding_controller.dart';

final onboardingProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );
