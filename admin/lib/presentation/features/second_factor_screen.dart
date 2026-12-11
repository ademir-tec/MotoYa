import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya_admin/composition/backend.dart';
import 'package:motoya_admin/composition/core/session.dart';
import 'package:motoya_admin/domain/core/session.dart';
import 'package:motoya_admin/presentation/core/session.dart';
import 'package:motoya_admin/presentation/core/theme.dart';
import 'package:motoya_admin/presentation/shared/ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:web/web.dart' as web;

/// Section 10.1: after the password, the 6 digits of Google Authenticator

/// or Microsoft Authenticator. The first time, a QR to scan.

class SecondFactorScreen extends ConsumerStatefulWidget {
  const SecondFactorScreen({super.key});

  @override
  ConsumerState<SecondFactorScreen> createState() => _SecondFactorScreenState();
}

class _SecondFactorScreenState extends ConsumerState<SecondFactorScreen> {
  final _code = TextEditingController();

  Map<String, dynamic>? _setup;

  String? _error;

  bool _busy = false;

  bool _loading = true;

  @override
  void initState() {
    super.initState();

    _start();
  }

  @override
  void dispose() {
    _code.dispose();

    super.dispose();
  }

  Future<void> _start() async {
    try {
      final result = await call('mfaStart');

      if (mounted) {
        setState(() {
          _setup = result['enrolled'] == true ? null : result;

          _loading = false;
        });
      }
    } on ActionFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;

          _loading = false;
        });
      }
    }
  }

  /// A random name for this browser, so a sign-in from a new computer can

  /// reach the owner. It says nothing about the person.

  String _device() {
    try {
      final saved = web.window.localStorage.getItem('motoya.equipo');

      if (saved != null) return saved;

      final random = Random.secure();

      final id = List.generate(
        16,

        (_) => random.nextInt(256),
      ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

      web.window.localStorage.setItem('motoya.equipo', id);

      return id;
    } on Object {
      return '';
    }
  }

  Future<void> _verify() async {
    if (_code.text.length != 6 || _busy) return;

    setState(() {
      _busy = true;

      _error = null;
    });

    try {
      await call('mfaVerify', {'code': _code.text, 'device': _device()});

      // The router moves on when the server marks this session.
    } on ActionFailure catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;

          _busy = false;

          _code.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final session = ref.watch(sessionProvider).value;

    final setup = _setup;

    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),

          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: setup == null ? 400 : 720),

            child: Panel(
              padding: const EdgeInsets.all(28),

              child: _loading
                  ? const LoadingBox()
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,

                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.shield_outlined,

                              color: AppColors.action,
                            ),

                            const SizedBox(width: 10),

                            Expanded(
                              child: Text(
                                setup == null
                                    ? 'Código de verificación'
                                    : 'Activa tu segundo factor',

                                style: text.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 6),

                        Text(
                          setup == null
                              ? 'Abre Google Authenticator o Microsoft '
                                    'Authenticator y escribe el código de '
                                    'MotoYa.'
                              : 'Es obligatorio para todo el equipo: aunque '
                                    'alguien sepa tu contraseña, no podrá '
                                    'entrar sin tu celular.',

                          style: text.bodyMedium?.copyWith(
                            color: AppColors.muted,
                          ),
                        ),

                        const SizedBox(height: 24),

                        if (setup != null)
                          _Setup(
                            url: setup['url'] as String,

                            secret: setup['secret'] as String,

                            code: _code,

                            onSubmit: _verify,

                            onChanged: () => setState(() {}),
                          )
                        else
                          CodeField(
                            controller: _code,

                            autofocus: true,

                            onChanged: (v) {
                              setState(() {});

                              if (v.length == 6) _verify();
                            },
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
                          onPressed: _busy || _code.text.length != 6
                              ? null
                              : _verify,

                          child: Text(
                            setup == null ? 'Verificar' : 'Activar y entrar',
                          ),
                        ),

                        const SizedBox(height: 4),

                        TextButton(
                          onPressed: signOut,

                          child: Text(
                            session is StaffSession
                                ? 'No soy ${session.name.split(' ').first}: '
                                      'cerrar sesión'
                                : 'Cerrar sesión',
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three steps: install, scan, type the first code.

class _Setup extends StatelessWidget {
  const _Setup({
    required this.url,

    required this.secret,

    required this.code,

    required this.onSubmit,

    required this.onChanged,
  });

  final String url;

  final String secret;

  final TextEditingController code;

  final VoidCallback onSubmit;

  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    Widget step(String n, String title, String detail) => Padding(
      padding: const EdgeInsets.only(bottom: 14),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          CircleAvatar(
            radius: 13,

            backgroundColor: AppColors.actionSoft,

            child: Text(
              n,

              style: const TextStyle(
                color: AppColors.action,

                fontWeight: FontWeight.w700,

                fontSize: 13,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(child: TwoLines(title, detail, wrap: true)),
        ],
      ),
    );

    final grouped = [
      for (var i = 0; i < secret.length; i += 4)
        secret.substring(i, min(i + 4, secret.length)),
    ].join(' ');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,

      children: [
        Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),

              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),

                borderRadius: BorderRadius.circular(12),
              ),

              child: QrImageView(data: url, size: 200),
            ),

            const SizedBox(height: 8),

            SizedBox(
              width: 222,

              child: SelectableText(
                grouped,

                textAlign: TextAlign.center,

                style: text.bodySmall?.copyWith(
                  fontFamily: 'monospace',

                  letterSpacing: 1,
                ),
              ),
            ),

            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: secret));

                showMessage(context, 'Clave copiada');
              },

              icon: const Icon(Icons.copy, size: 16),

              label: const Text('Copiar clave'),
            ),
          ],
        ),

        const SizedBox(width: 28),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              step(
                '1',

                'Instala una app autenticadora',

                'Google Authenticator o Microsoft Authenticator, gratis en '
                    'Play Store o App Store.',
              ),

              step(
                '2',

                'Escanea el código QR',

                'En la app toca "+" y "Escanear código QR". Si no puedes, '
                    'elige "Ingresar clave" y copia la clave de abajo del QR.',
              ),

              step(
                '3',

                'Escribe el código que aparece',

                'Son 6 dígitos que cambian cada 30 segundos.',
              ),

              CodeField(
                controller: code,

                onChanged: (v) {
                  onChanged();

                  if (v.length == 6) onSubmit();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
