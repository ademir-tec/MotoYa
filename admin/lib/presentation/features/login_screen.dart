import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/presentation/core/session.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';

/// Section 10.1: email and password. There is no "Crear cuenta": the

/// owner or an administrator creates each account.

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();

  final _password = TextEditingController();

  bool _busy = false;

  bool _hidden = true;

  String? _error;

  @override
  void dispose() {
    _email.dispose();

    _password.dispose();

    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;

      _error = null;
    });

    try {
      await auth.signInWithEmailAndPassword(
        email: _email.text.trim(),

        password: _password.text,
      );
    } on PanelAuthFailure catch (e) {
      setState(
        () => _error = switch (e.code) {
          'invalid-credential' ||
          'wrong-password' ||
          'user-not-found' ||
          'invalid-email' => 'Correo o contraseña incorrectos',

          'user-disabled' => 'Esta cuenta está desactivada',

          'too-many-requests' =>
            'Demasiados intentos. Espera unos minutos e inténtalo de nuevo',

          _ => 'No pudimos iniciar sesión. Inténtalo de nuevo',
        },
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();

    if (email.isEmpty) {
      setState(() => _error = 'Escribe tu correo para recibir el enlace');

      return;
    }

    try {
      await auth.sendPasswordResetEmail(email: email);
    } on PanelAuthFailure {
      // Same answer either way: nobody learns which emails have accounts.
    }

    if (mounted) {
      showMessage(
        context,

        'Si el correo tiene cuenta, te llegará un enlace para cambiar la '
        'contraseña',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final session = ref.watch(sessionProvider).value;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),

          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                const _Logo(),

                const SizedBox(height: 32),

                Panel(
                  padding: const EdgeInsets.all(28),

                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,

                      children: [
                        Text(
                          'Panel de soporte',

                          style: text.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),

                        const SizedBox(height: 4),

                        Text(
                          'Solo para el equipo de MotoYa',

                          style: text.bodyMedium?.copyWith(
                            color: AppColors.muted,
                          ),
                        ),

                        const SizedBox(height: 24),

                        if (session is NotStaff) ...[
                          _Notice(
                            'La cuenta ${session.email} no es del equipo de '
                            'MotoYa.',

                            action: TextButton(
                              onPressed: signOut,

                              child: const Text('Usar otra cuenta'),
                            ),
                          ),
                        ] else ...[
                          TextField(
                            controller: _email,

                            keyboardType: TextInputType.emailAddress,

                            autofillHints: const [AutofillHints.email],

                            decoration: const InputDecoration(
                              labelText: 'Correo',
                            ),
                          ),

                          const SizedBox(height: 12),

                          TextField(
                            controller: _password,

                            obscureText: _hidden,

                            autofillHints: const [AutofillHints.password],

                            onSubmitted: (_) => _busy ? null : _signIn(),

                            decoration: InputDecoration(
                              labelText: 'Contraseña',

                              suffixIcon: IconButton(
                                tooltip: _hidden ? 'Mostrar' : 'Ocultar',

                                icon: Icon(
                                  _hidden
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),

                                onPressed: () =>
                                    setState(() => _hidden = !_hidden),
                              ),
                            ),
                          ),

                          if (_error != null) ...[
                            const SizedBox(height: 12),

                            Text(
                              _error!,

                              style: text.bodyMedium?.copyWith(
                                color: AppColors.sos,
                              ),
                            ),
                          ],

                          const SizedBox(height: 20),

                          FilledButton(
                            onPressed: _busy ? null : _signIn,

                            child: _busy
                                ? const SizedBox(
                                    width: 20,

                                    height: 20,

                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,

                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Ingresar'),
                          ),

                          const SizedBox(height: 4),

                          TextButton(
                            onPressed: _forgot,

                            child: const Text('Olvidé mi contraseña'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                Text(
                  'La sesión se cierra tras 15 minutos sin uso.',

                  textAlign: TextAlign.center,

                  style: text.bodySmall?.copyWith(color: AppColors.muted),
                ),

                if (useEmulators) ...[
                  const SizedBox(height: 8),

                  Text(
                    'Modo de prueba: datos de ejemplo en los emuladores',

                    textAlign: TextAlign.center,

                    style: text.bodySmall?.copyWith(color: AppColors.action),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,

      children: [
        Container(
          width: 36,

          height: 36,

          decoration: BoxDecoration(
            color: AppColors.brand,

            borderRadius: BorderRadius.circular(10),
          ),

          child: const Icon(Icons.two_wheeler, color: Colors.white, size: 22),
        ),

        const SizedBox(width: 10),

        Text(
          'MotoYa',

          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,

            color: AppColors.brand,

            letterSpacing: -0.4,
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.action});

  final String message;

  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),

      decoration: BoxDecoration(
        color: AppColors.notice,

        borderRadius: BorderRadius.circular(10),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [Text(message), ?action],
      ),
    );
  }
}
