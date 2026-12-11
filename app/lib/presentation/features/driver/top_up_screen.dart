import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/top_up_screen.dart';
import 'package:motoya/composition/features/driver/wallet.dart';
import 'package:motoya/composition/features/driver/yape_mercado_pago.dart';
import 'package:motoya/composition/features/onboarding/onboarding_controller.dart';
import 'package:motoya/domain/features/driver/wallet.dart';
import 'package:motoya/domain/features/driver/yape_mercado_pago.dart';
import 'package:motoya/domain/features/fare/fare_rules.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/driver/wallet_screen.dart';
import 'package:motoya/presentation/shared/widgets/back_arrow.dart';

/// RF-C10: the driver tops up the balance. With Mercado Pago, by Yape

/// inside the app, credited at once and without showing MotoYa's own

/// number (the owner, 30 Sep 2026). Without it, the driver pays by Yape or

/// Plin and sends the operation number and the voucher for support to

/// confirm (RN-17).

class TopUpScreen extends ConsumerStatefulWidget {
  const TopUpScreen({super.key});

  @override
  ConsumerState<TopUpScreen> createState() => _TopUpScreenState();
}

class _TopUpScreenState extends ConsumerState<TopUpScreen> {
  double? _preset = 20.00;

  final _other = TextEditingController();

  final _code = TextEditingController();

  var _method = TopUpMethod.yape;

  Uint8List? _voucher;

  var _sending = false;

  String? _error;

  /// Yape by Mercado Pago: the driver's Yape number (their MotoYa phone,

  /// most of the time) and the approval code from the Yape app.

  final _yapePhone = TextEditingController();

  final _yapeCode = TextEditingController();

  @override
  void initState() {
    super.initState();

    _yapePhone.text = ref.read(onboardingProvider).phone ?? '';
  }

  @override
  void dispose() {
    _other.dispose();

    _code.dispose();

    _yapePhone.dispose();

    _yapeCode.dispose();

    super.dispose();
  }

  bool get _yapeReady =>
      _amountOk &&
      (_amount ?? 0) <= maxYapeTopUp &&
      isValidYapePhone(_yapePhone.text) &&
      isValidYapeCode(_yapeCode.text) &&
      !_sending;

  Future<void> _payWithYape() async {
    if (!_yapeReady) return;

    FocusScope.of(context).unfocus();

    final amount = _amount!;

    setState(() {
      _sending = true;

      _error = null;
    });

    final YapeOutcome outcome;

    try {
      outcome = await ref
          .read(walletServiceProvider)
          .payWithYape(
            amount: amount,

            phone: _yapePhone.text,

            code: _yapeCode.text,
          );
    } on TopUpError catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;

          _error = e.message;

          // Each approval code works once.

          _yapeCode.clear();
        });
      }

      return;
    }

    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    context.pop();

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          outcome == YapeOutcome.approved
              ? 'Recarga de ${formatSoles(amount)} aprobada. Tu saldo ya subió.'
              : 'Mercado Pago está confirmando tu pago. Tu saldo sube en unos '
                    'minutos.',
        ),
      ),
    );
  }

  double? get _amount {
    if (_preset != null) return _preset;

    final typed = double.tryParse(_other.text.trim().replaceAll(',', '.'));

    return typed == null ? null : (typed * 100).round() / 100;
  }

  bool get _amountOk => (_amount ?? 0) >= minTopUp;

  bool get _ready =>
      _amountOk &&
      isValidOperationCode(_code.text) &&
      _voucher != null &&
      !_sending;

  Future<void> _pickVoucher() async {
    final bytes = await ref.read(voucherPickerProvider)();

    if (bytes != null && mounted) setState(() => _voucher = bytes);
  }

  Future<void> _send() async {
    if (!_ready) return;

    setState(() {
      _sending = true;

      _error = null;
    });

    try {
      await ref
          .read(walletServiceProvider)
          .requestTopUp(
            amount: _amount!,

            method: _method,

            operationCode: _code.text,

            voucher: _voucher!,
          );
    } on TopUpError catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;

          _error = e.message;
        });
      }

      return;
    }

    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    context.pop();

    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Recarga enviada. Tu saldo sube cuando soporte la confirme.',
        ),
      ),
    );
  }

  Future<void> _copyNumber() async {
    await Clipboard.setData(const ClipboardData(text: motoyaTopUpNumber));

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Número copiado')));
  }

  /// Pay by Yape here: the number and the approval code go to Mercado

  /// Pago, and the balance goes up as soon as it approves.

  List<Widget> _yapeByMercadoPago(double? amount) {
    final text = Theme.of(context).textTheme;

    final tooMuch = (amount ?? 0) > maxYapeTopUp;

    return [
      const SizedBox(height: 20),

      _Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,

          children: [
            Row(
              children: [
                Container(
                  width: 40,

                  height: 40,

                  alignment: Alignment.center,

                  decoration: BoxDecoration(
                    color: const Color(0xFF742384),

                    borderRadius: BorderRadius.circular(10),
                  ),

                  child: const Text(
                    'Y',

                    style: TextStyle(
                      color: Colors.white,

                      fontWeight: FontWeight.w800,

                      fontSize: 20,
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Text('Paga con Yape', style: text.titleMedium),

                      Text(
                        'Sin salir de MotoYa, por Mercado Pago',

                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const Divider(height: 28),

            const _StepTitle(n: 1, title: 'Tu celular con Yape'),

            const SizedBox(height: 10),

            TextField(
              controller: _yapePhone,

              keyboardType: TextInputType.phone,

              maxLength: 9,

              inputFormatters: [FilteringTextInputFormatter.digitsOnly],

              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.phone_iphone),

                hintText: '987654321',

                counterText: '',
              ),

              onChanged: (_) => setState(() => _error = null),
            ),

            const Divider(height: 28),

            const _StepTitle(n: 2, title: 'Código de aprobación'),

            const SizedBox(height: 10),

            TextField(
              controller: _yapeCode,

              keyboardType: TextInputType.number,

              maxLength: 6,

              inputFormatters: [FilteringTextInputFormatter.digitsOnly],

              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.lock_outline),

                hintText: '6 dígitos',

                helperText:
                    'Ábrelo en tu app Yape, en "Código de aprobación". Dura '
                    'poco: úsalo al momento',

                helperMaxLines: 2,

                counterText: '',
              ),

              onChanged: (_) => setState(() => _error = null),
            ),
          ],
        ),
      ),

      const SizedBox(height: 16),

      Container(
        padding: const EdgeInsets.all(14),

        decoration: BoxDecoration(
          color: AppColors.positiveSoft,

          borderRadius: BorderRadius.circular(14),
        ),

        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            const Icon(Icons.bolt, color: AppColors.positive),

            const SizedBox(width: 10),

            Expanded(
              child: Text(
                tooMuch
                    ? 'Con Yape puedes recargar hasta '
                          '${formatSoles(maxYapeTopUp)} por vez.'
                    : 'Tu saldo sube apenas Yape aprueba el pago, a cualquier '
                          'hora. Tus datos de Yape van directo a Mercado Pago.',

                style: text.bodyMedium,
              ),
            ),
          ],
        ),
      ),

      if (_error != null) ...[
        const SizedBox(height: 12),

        Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.sos)),
      ],

      const SizedBox(height: 16),

      FilledButton.icon(
        onPressed: _yapeReady ? _payWithYape : null,

        icon: _sending
            ? const SizedBox(
                width: 20,

                height: 20,

                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : const Icon(Icons.check),

        label: Text(
          amount == null || !_amountOk || tooMuch
              ? 'Pagar con Yape'
              : 'Pagar ${formatSoles(amount)} con Yape',
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final account = ref.watch(driverAccountProvider);

    final amount = _amount;

    return Scaffold(
      backgroundColor: AppColors.surfaceAlt,

      appBar: AppBar(
        leading: const BackArrow(fallback: '/conductor/perfil'),

        title: const Text('Recargar saldo'),

        actions: [
          IconButton(
            tooltip: 'Ayuda',

            icon: const Icon(Icons.help_outline),

            onPressed: () => context.push('/soporte'),
          ),
        ],
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),

        children: [
          _Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,

              children: [
                Text(
                  'SALDO DISPONIBLE',

                  style: text.labelMedium?.copyWith(
                    color: AppColors.textMuted,

                    letterSpacing: 0.5,
                  ),
                ),

                const SizedBox(height: 4),

                Row(
                  children: [
                    Expanded(
                      child: Text(
                        formatSoles(account.balance),

                        style: text.displaySmall,
                      ),
                    ),

                    TextButton.icon(
                      onPressed: () => context.push('/conductor/saldo'),

                      icon: const Icon(Icons.history, size: 20),

                      label: const Text('Historial'),
                    ),
                  ],
                ),

                Text(
                  'Solo para pagar la comisión de MotoYa',

                  style: text.bodySmall,
                ),

                const Divider(height: 24),

                Row(
                  children: [
                    const Icon(
                      Icons.local_gas_station_outlined,

                      size: 20,

                      color: AppColors.brand,
                    ),

                    const SizedBox(width: 8),

                    Expanded(
                      child: Text('Comisión por viaje', style: text.bodyMedium),
                    ),

                    Text(
                      'S/ 0.333 por km',

                      style: text.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Row(
            children: [
              Expanded(
                child: Text('Selecciona el monto', style: text.titleMedium),
              ),

              Text('Mínimo ${formatSoles(minTopUp)}', style: text.bodySmall),
            ],
          ),

          const SizedBox(height: 10),

          Row(
            children: [
              for (final (i, preset) in topUpPresets.indexed) ...[
                if (i > 0) const SizedBox(width: 10),

                Expanded(
                  child: _AmountChip(
                    label: 'S/ ${preset.toStringAsFixed(0)}',

                    selected: _preset == preset,

                    onTap: () {
                      FocusScope.of(context).unfocus();

                      setState(() {
                        _preset = preset;

                        _other.clear();
                      });
                    },
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 10),

          TextField(
            controller: _other,

            keyboardType: const TextInputType.numberWithOptions(decimal: true),

            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            ],

            decoration: InputDecoration(
              prefixText: 'S/ ',

              hintText: 'Ingresa otro monto',

              filled: true,

              fillColor: AppColors.surface,

              errorText: _preset == null && _other.text.isNotEmpty && !_amountOk
                  ? 'La recarga mínima es ${formatSoles(minTopUp)}'
                  : null,
            ),

            onTap: () => setState(() => _preset = null),

            onChanged: (_) => setState(() => _preset = null),
          ),

          if (ref.watch(yapeByMercadoPagoProvider))
            ..._yapeByMercadoPago(amount)
          else ...[
            const SizedBox(height: 20),

            Text('Método de pago', style: text.titleMedium),

            const SizedBox(height: 10),

            Row(
              children: [
                for (final method in TopUpMethod.values) ...[
                  if (method != TopUpMethod.values.first)
                    const SizedBox(width: 10),

                  Expanded(
                    child: _MethodCard(
                      method: method,

                      selected: _method == method,

                      onTap: () => setState(() => _method = method),
                    ),
                  ),
                ],
              ],
            ),

            const SizedBox(height: 16),

            _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,

                children: [
                  _StepTitle(
                    n: 1,

                    title:
                        '${_method == TopUpMethod.yape ? 'Yapea' : 'Plinea'} '
                        '${amount == null ? '' : '${formatSoles(amount)} '}'
                        'al número de MotoYa',
                  ),

                  const SizedBox(height: 10),

                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),

                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,

                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            formatPhone(motoyaTopUpNumber),

                            style: text.headlineSmall?.copyWith(
                              letterSpacing: 1,
                            ),
                          ),
                        ),

                        TextButton.icon(
                          onPressed: _copyNumber,

                          icon: const Icon(Icons.copy, size: 18),

                          label: const Text('Copiar'),
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 28),

                  const _StepTitle(n: 2, title: 'Número de operación'),

                  const SizedBox(height: 10),

                  TextField(
                    controller: _code,

                    keyboardType: TextInputType.number,

                    maxLength: 8,

                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],

                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.tag),

                      hintText: 'Ej. 84920135',

                      helperText: 'Lo ves en el comprobante: 6 a 8 dígitos',

                      counterText: '',
                    ),

                    onChanged: (_) => setState(() => _error = null),
                  ),

                  const Divider(height: 28),

                  const _StepTitle(n: 3, title: 'Captura del comprobante'),

                  const SizedBox(height: 10),

                  _VoucherPicker(voucher: _voucher, onPick: _pickVoucher),
                ],
              ),
            ),

            const SizedBox(height: 16),

            Container(
              padding: const EdgeInsets.all(14),

              decoration: BoxDecoration(
                color: AppColors.notice,

                borderRadius: BorderRadius.circular(14),

                border: Border.all(color: AppColors.noticeBorder),
              ),

              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,

                children: [
                  const Icon(Icons.schedule, color: AppColors.action),

                  const SizedBox(width: 10),

                  Expanded(
                    child: Text(
                      'Soporte revisa las recargas de 8:00 a 20:00, en menos de '
                      '15 minutos. Tu saldo sube cuando la confirma. No cobramos '
                      'comisión por recargar.',

                      style: text.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 12),

              Text(
                _error!,

                style: text.bodyMedium?.copyWith(color: AppColors.sos),
              ),
            ],

            const SizedBox(height: 16),

            FilledButton.icon(
              onPressed: _ready ? _send : null,

              icon: _sending
                  ? const SizedBox(
                      width: 20,

                      height: 20,

                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Icon(Icons.check),

              label: Text(
                amount == null || !_amountOk
                    ? 'Enviar recarga'
                    : 'Enviar recarga (${formatSoles(amount)})',
              ),
            ),
          ],

          const SizedBox(height: 8),

          TextButton(
            onPressed: () => context.push('/soporte'),

            child: const Text('¿Problemas con tu recarga? Contacta a soporte'),
          ),

          if (account.movements.isNotEmpty) ...[
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: Text('Últimos movimientos', style: text.titleMedium),
                ),

                TextButton(
                  onPressed: () => context.push('/conductor/saldo'),

                  child: const Text('Ver todo'),
                ),
              ],
            ),

            const SizedBox(height: 4),

            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,

                borderRadius: BorderRadius.circular(16),
              ),

              child: Column(
                children: [
                  for (final (i, m) in account.movements.take(3).indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 64),

                    MovementTile(m),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),

    decoration: BoxDecoration(
      color: AppColors.surface,

      borderRadius: BorderRadius.circular(16),
    ),

    child: child,
  );
}

class _AmountChip extends StatelessWidget {
  const _AmountChip({
    required this.label,

    required this.selected,

    required this.onTap,
  });

  final String label;

  final bool selected;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,

    button: true,

    child: Material(
      color: selected ? AppColors.actionSoft : AppColors.surface,

      borderRadius: BorderRadius.circular(14),

      child: InkWell(
        borderRadius: BorderRadius.circular(14),

        onTap: onTap,

        child: Container(
          height: 56,

          alignment: Alignment.center,

          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),

            border: Border.all(
              color: selected ? AppColors.action : AppColors.border,

              width: selected ? 2 : 1,
            ),
          ),

          child: Text(label, style: Theme.of(context).textTheme.titleLarge),
        ),
      ),
    ),
  );
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.method,

    required this.selected,

    required this.onTap,
  });

  final TopUpMethod method;

  final bool selected;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final (color, letter) = switch (method) {
      TopUpMethod.yape => (const Color(0xFF6A1B9A), 'Y'),

      TopUpMethod.plin => (const Color(0xFF00B5E2), 'P'),
    };

    return Semantics(
      selected: selected,

      button: true,

      child: Material(
        color: AppColors.surface,

        borderRadius: BorderRadius.circular(14),

        child: InkWell(
          borderRadius: BorderRadius.circular(14),

          onTap: onTap,

          child: Container(
            padding: const EdgeInsets.all(12),

            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),

              border: Border.all(
                color: selected ? AppColors.action : AppColors.border,

                width: selected ? 2 : 1,
              ),
            ),

            child: Row(
              children: [
                Container(
                  width: 40,

                  height: 40,

                  alignment: Alignment.center,

                  decoration: BoxDecoration(
                    color: color,

                    borderRadius: BorderRadius.circular(10),
                  ),

                  child: Text(
                    letter,

                    style: text.titleLarge?.copyWith(color: Colors.white),
                  ),
                ),

                const SizedBox(width: 10),

                Expanded(child: Text(method.label, style: text.titleMedium)),

                if (selected)
                  const Icon(Icons.check_circle, color: AppColors.action),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StepTitle extends StatelessWidget {
  const _StepTitle({required this.n, required this.title});

  final int n;

  final String title;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return Row(
      children: [
        CircleAvatar(
          radius: 12,

          backgroundColor: AppColors.brand,

          child: Text(
            '$n',

            style: text.labelMedium?.copyWith(color: Colors.white),
          ),
        ),

        const SizedBox(width: 10),

        Expanded(child: Text(title, style: text.titleSmall)),
      ],
    );
  }
}

class _VoucherPicker extends StatelessWidget {
  const _VoucherPicker({required this.voucher, required this.onPick});

  final Uint8List? voucher;

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final picked = voucher;

    return Material(
      color: AppColors.surfaceAlt,

      borderRadius: BorderRadius.circular(12),

      child: InkWell(
        borderRadius: BorderRadius.circular(12),

        onTap: onPick,

        child: Padding(
          padding: const EdgeInsets.all(12),

          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),

                child: Container(
                  width: 52,

                  height: 52,

                  color: AppColors.actionSoft,

                  child: picked == null
                      ? const Icon(
                          Icons.receipt_long_outlined,

                          color: AppColors.brand,
                        )
                      : Image.memory(picked, fit: BoxFit.cover),
                ),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,

                  children: [
                    Text(
                      picked == null
                          ? 'Subir captura del pago'
                          : 'Captura lista',

                      style: text.titleSmall,
                    ),

                    Text(
                      picked == null
                          ? 'Soporte la compara con el estado de cuenta'
                          : 'Toca para cambiarla',

                      style: text.bodySmall,
                    ),
                  ],
                ),
              ),

              Icon(
                picked == null
                    ? Icons.add_photo_alternate_outlined
                    : Icons.check_circle,

                color: picked == null ? AppColors.brand : AppColors.positive,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
