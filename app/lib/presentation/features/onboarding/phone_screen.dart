import "package:motoya/config/runtime.dart" show standaloneDemo;
import 'package:motoya/domain/demo_controls.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/composition/features/onboarding/phone_auth_service.dart';
import 'package:motoya/composition/features/onboarding/session_service.dart';
import 'package:motoya/domain/features/onboarding/session_service.dart';
import 'package:motoya/domain/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/onboarding/phone_auth_service.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/legal/legal_screen.dart';
import 'package:motoya/presentation/shared/widgets/onboarding_scaffold.dart';

class PhoneScreen extends ConsumerStatefulWidget {
  const PhoneScreen({super.key});

  @override
  ConsumerState<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends ConsumerState<PhoneScreen> {
  static const resendSeconds = 60;

  final _phone = TextEditingController();

  final _code = TextEditingController();

  final _codeFocus = FocusNode();

  bool _codeSent = false;

  bool _busy = false;

  String? _error;

  int _resendIn = 0;

  Timer? _timer;

  /// Set once the number is verified, so Android reading the SMS and the

  /// typed code cannot both move on.

  bool _done = false;
  bool _profilePending = false;
  int _profileReadId = 0;

  @override
  void dispose() {
    _timer?.cancel();

    _phone.dispose();

    _code.dispose();

    _codeFocus.dispose();

    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '');

  Future<void> _sendCode() async {
    if (!isValidPeruMobile(_digits)) {
      setState(
        () => _error = 'Escribe un celular de 9 dígitos que empiece con 9',
      );

      return;
    }

    _done = false;

    setState(() {
      _busy = true;

      _error = null;
    });

    try {
      await ref
          .read(phoneAuthServiceProvider)
          .sendCode(_digits, onAutoVerified: _verified);
    } on PhoneAuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;

          _error = e.message;
        });
      }

      return;
    }

    if (!mounted || _done) return;

    setState(() {
      _busy = false;

      _codeSent = true;

      _code.clear();
    });

    _startResendTimer();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _codeSent && !_done) _codeFocus.requestFocus();
    });
  }

  void _startResendTimer() {
    _timer?.cancel();

    setState(() => _resendIn = resendSeconds);

    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_resendIn <= 1) t.cancel();

      setState(() => _resendIn--);
    });
  }

  Future<void> _verify() async {
    if (_busy || _done) return;
    setState(() {
      _busy = true;

      _error = null;
    });

    final bool ok;

    try {
      ok = await ref
          .read(phoneAuthServiceProvider)
          .verifyCode(_digits, _code.text);
    } on PhoneAuthFailure catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;

          _error = e.message;
        });
      }

      return;
    }

    if (!mounted) return;

    setState(() => _busy = false);

    if (!ok) {
      setState(
        () => _error =
            'El código no es correcto. Revisa el SMS e inténtalo de nuevo',
      );

      return;
    }

    _verified();
  }

  void _verified() {
    if (_done || !mounted) return;

    _done = true;

    _timer?.cancel();

    ref.read(onboardingProvider.notifier).phoneVerified(_digits);

    unawaited(_loadVerifiedProfile());
  }

  Future<void> _loadVerifiedProfile() async {
    final readId = ++_profileReadId;
    final mode = ref.read(onboardingProvider).mode;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await ref.read(sessionLoaderProvider)();
      if (!mounted || readId != _profileReadId) return;
      if (session != null && !session.profileLoaded) {
        _profileLoadFailed();
        return;
      }
      if (session != null) {
        ref.read(onboardingProvider.notifier)
          ..restore(session)
          ..chooseMode(mode);
      }
      final destination = mode == AppMode.driver
          ? '/conductor/registro'
          : session == null
          ? '/avatar'
          : startRouteFor(session);
      context.go(destination);
    } on Object {
      if (mounted && readId == _profileReadId) _profileLoadFailed();
    }
  }

  void _profileLoadFailed() {
    setState(() {
      _busy = false;
      _profilePending = true;
      _error =
          'Tu celular ya está verificado, pero no pudimos cargar tu perfil. '
          'Revisa tu conexión y vuelve a intentarlo.';
    });
  }

  void _editPhone() {
    _timer?.cancel();
    _profileReadId++;

    _done = false;

    setState(() {
      _codeSent = false;
      _profilePending = false;

      _resendIn = 0;

      _error = null;

      _code.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final isFake = ref.watch(phoneAuthServiceProvider) is DemoPhoneAuth;

    final Widget action = _profilePending
        ? FilledButton(
            onPressed: _busy ? null : _loadVerifiedProfile,
            child: _busy
                ? const _ButtonSpinner()
                : const Text('Reintentar cargar mi perfil'),
          )
        : _codeSent
        ? FilledButton(
            onPressed: _busy || _code.text.length < 6 ? null : _verify,

            child: _busy
                ? const _ButtonSpinner()
                : const Text('Verificar y continuar'),
          )
        : FilledButton(
            onPressed: _busy ? null : _sendCode,

            child: _busy
                ? const _ButtonSpinner()
                : Text(
                    standaloneDemo
                        ? 'Continuar en demo'
                        : 'Enviar código por SMS',
                  ),
          );

    return OnboardingScaffold(
      step: 2,

      action: action,

      children: [
        Text('Ingresa tu número de celular', style: text.headlineLarge),

        const SizedBox(height: 8),

        Text(
          standaloneDemo
              ? 'Modo demo: no enviamos SMS. Usa el código de prueba 123456.'
              : 'Te enviaremos un código por SMS para verificar tu cuenta.',

          style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),

        const SizedBox(height: 24),

        TextField(
          controller: _phone,

          enabled: !_codeSent && !_busy && !_done,

          keyboardType: TextInputType.phone,

          autofillHints: const [AutofillHints.telephoneNumberNational],

          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,

            LengthLimitingTextInputFormatter(9),
          ],

          style: text.headlineSmall,

          decoration: InputDecoration(
            labelText: 'Número de celular',

            hintText: '9XX XXX XXX',

            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 8),

              child: Text('🇵🇪  +51', style: text.titleLarge),
            ),

            prefixIconConstraints: const BoxConstraints(
              minWidth: 0,

              minHeight: 0,
            ),

            suffixIcon: _codeSent || _done
                ? IconButton(
                    icon: const Icon(Icons.edit_outlined),

                    tooltip: 'Cambiar número',

                    onPressed: _busy ? null : _editPhone,
                  )
                : null,
          ),

          onSubmitted: (_) => _sendCode(),
        ),

        if (_codeSent && !_done) ...[
          const SizedBox(height: 24),

          Text('Código de 6 dígitos enviado por SMS', style: text.bodyMedium),

          const SizedBox(height: 10),

          _CodeField(
            controller: _code,

            focusNode: _codeFocus,

            onChanged: (_) => setState(() => _error = null),

            onCompleted: _verify,
          ),

          const SizedBox(height: 12),

          Center(
            child: _resendIn > 0
                ? Text(
                    'Reenviar código en ${_resendIn ~/ 60}:${(_resendIn % 60).toString().padLeft(2, '0')}',

                    style: text.bodySmall,
                  )
                : TextButton(
                    onPressed: _busy ? null : _sendCode,

                    child: const Text('Reenviar código por SMS'),
                  ),
          ),

          if (isFake)
            Center(
              child: Text(
                'Modo de prueba: el código es $demoPhoneCode',

                style: text.bodySmall,
              ),
            ),
        ],

        if (_error != null) ...[
          const SizedBox(height: 12),

          Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.sos)),
        ],

        const SizedBox(height: 24),

        Container(
          padding: const EdgeInsets.all(14),

          decoration: BoxDecoration(
            color: AppColors.notice,

            borderRadius: BorderRadius.circular(12),

            border: Border.all(color: AppColors.noticeBorder),
          ),

          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,

            children: [
              const Icon(Icons.shield_outlined, color: AppColors.action),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  'Tu número solo se usa para tu cuenta y tus viajes. Nunca se muestra a los conductores ni se comparte con terceros.',

                  style: text.bodyMedium,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        const LegalConsent(),
      ],
    );
  }
}

/// The original six boxes, with a native input covering their whole tap area.
class _CodeField extends StatelessWidget {
  const _CodeField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onCompleted,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onCompleted;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Stack(
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([controller, focusNode]),
          builder: (context, _) => Row(
            children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    key: ValueKey('sms-box-$i'),
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: focusNode.hasFocus && i == controller.text.length
                            ? AppColors.action
                            : AppColors.border,
                        width: focusNode.hasFocus && i == controller.text.length
                            ? 1.5
                            : 1,
                      ),
                    ),
                    child: Text(
                      i < controller.text.length ? controller.text[i] : '',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Positioned.fill(
          child: TextField(
            key: const ValueKey('sms-code-input'),
            controller: controller,
            focusNode: focusNode,
            keyboardType: const TextInputType.numberWithOptions(
              signed: false,
              decimal: false,
            ),
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            enableSuggestions: false,
            autocorrect: false,
            showCursor: false,
            enableInteractiveSelection: false,
            style: const TextStyle(color: Colors.transparent),
            decoration: const InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            onChanged: (value) {
              onChanged(value);
              if (value.length == 6) onCompleted();
            },
            onSubmitted: (value) {
              if (value.length == 6) onCompleted();
            },
          ),
        ),
      ],
    ),
  );
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 22,

      height: 22,

      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
    );
  }
}
