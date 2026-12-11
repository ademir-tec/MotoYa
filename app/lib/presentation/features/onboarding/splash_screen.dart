import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/passenger/passenger_home_controller.dart';
import 'package:motoya/composition/features/places/location_service.dart';

/// The first screen when the app opens: Huamanga, the logo and the
/// slogan, while the passenger's location is found. Then [target].
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, required this.target});

  /// Where the app goes next: home with a saved session, the welcome
  /// otherwise.
  final String target;

  /// Long enough to read the slogan, short enough not to annoy.
  static const minimum = Duration(milliseconds: 1200);
  static const maximum = Duration(seconds: 4);

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool get _locating => widget.target == '/pasajero';

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final shown = Future<void>.delayed(SplashScreen.minimum);
    if (_locating) {
      try {
        // Only when the permission was given before: asking belongs to the
        // home screen, not to a photo.
        if (await ref.read(locationServiceProvider).isGranted()) {
          await ref
              .read(passengerHomeProvider.notifier)
              .locateOnStart()
              .timeout(SplashScreen.maximum);
        }
      } on Object {
        // No fix in time: home keeps looking.
      }
    }
    await shown;
    if (mounted) context.go(widget.target);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFFD92D20),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Plaza Mayor de Huamanga, the logo and "Tú pones el precio,
            // nosotros la moto." are in the picture itself.
            Image.asset(
              'assets/brand/splash.jpg',
              fit: BoxFit.cover,
              semanticLabel: 'MotoYa. Tú pones el precio, nosotros la moto.',
            ),
            if (_locating)
              Align(
                alignment: const Alignment(0, 0.8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Buscando tu ubicación…',
                      style: text.bodyLarge?.copyWith(color: Colors.white),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
