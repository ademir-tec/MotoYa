import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/backend.dart';
import 'core/router.dart';
import 'core/session.dart';
import 'core/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  await startBackend();
  runApp(const ProviderScope(child: PanelApp()));
}

/// The support and administration panel (admin.motoya.pe, section 10).
class PanelApp extends ConsumerWidget {
  const PanelApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only the first load: a later refresh (a renewed token) must not
    // rebuild the pages and lose what the person was typing.
    final ready = ref.watch(sessionProvider.select((s) => s.hasValue));
    return MaterialApp.router(
      title: 'MotoYa · Panel',
      debugShowCheckedModeBanner: false,
      theme: panelTheme(),
      locale: const Locale('es', 'PE'),
      supportedLocales: const [Locale('es', 'PE'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      // Inside the app, where text direction and focus order exist.
      builder: (context, child) => InactivityGuard(
        child: ready
            ? child ?? const SizedBox.shrink()
            : const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
    );
  }
}
