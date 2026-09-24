import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/widgets/onboarding_scaffold.dart';
import 'onboarding_controller.dart';
import 'phone_auth_service.dart';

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
    setState(() {
      _busy = true;
      _error = null;
    });
    await ref.read(phoneAuthServiceProvider).sendCode(_digits);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _codeSent = true;
      _code.clear();
    });
    _startResendTimer();
    _codeFocus.requestFocus();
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
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(phoneAuthServiceProvider)
        .verifyCode(_digits, _code.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) {
      setState(
        () => _error =
            'El código no es correcto. Revisa el SMS e inténtalo de nuevo',
      );
      return;
    }
    ref.read(onboardingProvider.notifier).phoneVerified(_digits);
    final isDriver = ref.read(onboardingProvider).mode == AppMode.driver;
    context.push(isDriver ? '/conductor/registro' : '/avatar');
  }

  void _editPhone() {
    _timer?.cancel();
    setState(() {
      _codeSent = false;
      _resendIn = 0;
      _error = null;
      _code.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isFake = ref.watch(phoneAuthServiceProvider) is FakePhoneAuthService;

    final Widget action = _codeSent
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
                : const Text('Enviar código por SMS'),
          );

    return OnboardingScaffold(
      step: 2,
      action: action,
      children: [
        Text('Ingresa tu número de celular', style: text.headlineLarge),
        const SizedBox(height: 8),
        Text(
          'Te enviaremos un código por SMS para verificar tu cuenta.',
          style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _phone,
          enabled: !_codeSent,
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
            suffixIcon: _codeSent
                ? IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Cambiar número',
                    onPressed: _editPhone,
                  )
                : null,
          ),
          onSubmitted: (_) => _sendCode(),
        ),
        if (_codeSent) ...[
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
                'Modo de prueba: el código es ${FakePhoneAuthService.testCode}',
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
      ],
    );
  }
}

/// Six boxes over one hidden text field, so paste and SMS autofill still work.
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GestureDetector(
      onTap: focusNode.requestFocus,
      child: Stack(
        children: [
          Opacity(
            opacity: 0,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              onChanged: (value) {
                onChanged(value);
                if (value.length == 6) onCompleted();
              },
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([controller, focusNode]),
            builder: (context, _) {
              final value = controller.text;
              return Row(
                children: [
                  for (var i = 0; i < 6; i++) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: focusNode.hasFocus && i == value.length
                                ? AppColors.action
                                : AppColors.border,
                            width: focusNode.hasFocus && i == value.length
                                ? 1.5
                                : 1,
                          ),
                        ),
                        child: Text(
                          i < value.length ? value[i] : '',
                          style: text.headlineMedium,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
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
