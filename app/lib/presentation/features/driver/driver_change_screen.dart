import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:motoya/composition/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/my_driver.dart';
import 'package:motoya/domain/features/driver/registration/driver_application.dart';
import 'package:motoya/domain/shared/format.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/driver/my_driver.dart';
import 'package:motoya/presentation/features/driver/registration/document_fields.dart';
import 'package:motoya/presentation/shared/photo_picker.dart';

/// RF-C25: "Modificar y enviar a revisión". The driver says what changed
/// (a new motorbike, a renewed SOAT or licence, a new colour, the helmet,
/// the payment QR), takes the photos again and sends it; support decides
/// and meanwhile the driver keeps working with the approved data. Name and
/// DNI only support changes.
class DriverChangeScreen extends ConsumerStatefulWidget {
  const DriverChangeScreen({super.key});

  @override
  ConsumerState<DriverChangeScreen> createState() => _DriverChangeScreenState();
}

class _DriverChangeScreenState extends ConsumerState<DriverChangeScreen> {
  DriverChangeDraft? _draft;
  Map<String, String> _errors = const {};
  var _sending = false;

  final _brand = TextEditingController();
  final _model = TextEditingController();
  final _color = TextEditingController();
  final _plate = TextEditingController();
  final _year = TextEditingController();

  @override
  void dispose() {
    for (final c in [_brand, _model, _color, _plate, _year]) {
      c.dispose();
    }
    super.dispose();
  }

  void _choose(DriverChangeKind kind, MyDriver me) {
    for (final c in [_brand, _model, _color, _plate, _year]) {
      c.clear();
    }
    setState(() {
      _errors = const {};
      _draft = DriverChangeDraft(
        kind: kind,
        // The helmet answer flips what the data says now.
        helmet: kind == DriverChangeKind.helmet
            ? !me.documents.passengerHelmet
            : null,
      );
    });
  }

  void _edit(DriverChangeDraft Function(DriverChangeDraft) change) {
    setState(() {
      _draft = change(_draft!);
      if (_errors.isNotEmpty) _errors = const {};
    });
  }

  Future<void> _photo(DocKind kind) async {
    final bytes = await pickPhoto(context, ref);
    if (bytes == null || !mounted) return;
    _edit((d) => d.withPhoto(kind, bytes));
  }

  Future<void> _date(DateTime? current, void Function(DateTime) set) async {
    final picked = await pickExpiryDate(context, current);
    if (picked != null) set(picked);
  }

  void _back() {
    if (_draft != null) {
      setState(() {
        _draft = null;
        _errors = const {};
      });
      return;
    }
    context.canPop() ? context.pop() : context.go('/conductor/perfil');
  }

  Future<void> _send(MyDriver me) async {
    final draft = _draft!;
    final errors = validateChange(draft, me, DateTime.now());
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    setState(() => _sending = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(myDriverServiceProvider).requestChange(draft);
    } on RegistrationFailure catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    context.canPop() ? context.pop() : context.go('/conductor/perfil');
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Enviado a revisión. Sigues trabajando con tus datos aprobados',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(myDriverProvider);
    final draft = _draft;
    return PopScope(
      canPop: draft == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Volver',
            onPressed: _back,
          ),
          title: Text(draft?.kind.label ?? 'Modificar mis datos'),
        ),
        body: me == null
            ? const Center(child: CircularProgressIndicator())
            : me.changeInReview
            ? _Waiting(me.change!)
            : draft == null
            ? _Choices(me: me, onChoose: (k) => _choose(k, me))
            : _form(me, draft),
      ),
    );
  }

  Widget _form(MyDriver me, DriverChangeDraft d) {
    final text = Theme.of(context).textTheme;
    final s = me.summary;
    final docs = me.documents;
    final now = switch (d.kind) {
      DriverChangeKind.motorbike =>
        '${s.motorbike} ${s.color.toLowerCase()} · ${docs.year} · placa '
            '${s.plate}',
      DriverChangeKind.color => '${s.motorbike} ${s.color.toLowerCase()}',
      DriverChangeKind.soat => 'SOAT vence ${formatDate(docs.soatExpires)}',
      DriverChangeKind.license =>
        'Licencia ${docs.licenseClass}, vence '
            '${formatDate(docs.licenseExpires)}',
      DriverChangeKind.helmet =>
        docs.passengerHelmet
            ? 'Llevas casco para el pasajero'
            : 'No llevas casco para el pasajero',
      DriverChangeKind.paymentQr => 'El QR que enviaste al registrarte',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text('Ahora: $now', style: text.bodyMedium),
              ),
              const SizedBox(height: 16),
              ...switch (d.kind) {
                DriverChangeKind.motorbike => _motorbike(d),
                DriverChangeKind.color => _colorFields(d),
                DriverChangeKind.soat => _soat(d),
                DriverChangeKind.license => _license(d),
                DriverChangeKind.helmet => _helmet(d),
                DriverChangeKind.paymentQr => _qr(d),
              },
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_errors.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _errors['helmet'] ?? 'Revisa lo marcado en rojo',
                      textAlign: TextAlign.center,
                      style: text.bodyMedium?.copyWith(color: AppColors.sos),
                    ),
                  ),
                FilledButton(
                  onPressed: _sending ? null : () => _send(me),
                  child: _sending
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const Text('Enviar a revisión'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tile(DriverChangeDraft d, DocKind kind) => DocPhotoTile(
    kind: kind,
    bytes: d.photos[kind],
    error: _errors[kind.name],
    onTap: () => _photo(kind),
  );

  Widget _soatDate(DriverChangeDraft d) => ExpiryField(
    label: 'Vencimiento del SOAT',
    value: d.soatExpires,
    error: _errors['soatExpires'],
    onTap: () =>
        _date(d.soatExpires, (v) => _edit((d) => d.copyWith(soatExpires: v))),
  );

  Widget _colorField() => TextField(
    controller: _color,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(
      labelText: 'Color',
      hintText: 'Rojo',
      errorText: _errors['color'],
    ),
    onChanged: (v) => _edit((d) => d.copyWith(color: v)),
  );

  List<Widget> _motorbike(DriverChangeDraft d) => [
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: _brand,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Marca',
              hintText: 'Honda',
              errorText: _errors['brand'],
            ),
            onChanged: (v) => _edit((d) => d.copyWith(brand: v)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _model,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Modelo',
              hintText: 'XR150L',
              errorText: _errors['model'],
            ),
            onChanged: (v) => _edit((d) => d.copyWith(model: v)),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(child: _colorField()),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _year,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Año',
              hintText: '2024',
              counterText: '',
              errorText: _errors['year'],
            ),
            onChanged: (v) => _edit(
              (d) => int.tryParse(v) == null
                  ? d.copyWith(clearYear: true)
                  : d.copyWith(year: int.parse(v)),
            ),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _plate,
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(
        labelText: 'Placa',
        hintText: '1234-5A',
        errorText: _errors['plate'],
      ),
      onChanged: (v) => _edit((d) => d.copyWith(plate: normalizePlate(v))),
    ),
    const SizedBox(height: 12),
    _tile(d, DocKind.motorbike),
    _tile(d, DocKind.tiv),
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: const Text('La moto está a mi nombre'),
      subtitle: _errors['ownsMotorbike'] == null
          ? const Text('Tu nombre debe figurar en la tarjeta de propiedad')
          : Text(
              _errors['ownsMotorbike']!,
              style: const TextStyle(color: AppColors.sos),
            ),
      value: d.ownsMotorbike,
      onChanged: (v) => _edit((d) => d.copyWith(ownsMotorbike: v ?? false)),
    ),
    const SizedBox(height: 8),
    _tile(d, DocKind.soat),
    _soatDate(d),
  ];

  List<Widget> _colorFields(DriverChangeDraft d) => [
    _colorField(),
    const SizedBox(height: 12),
    _tile(d, DocKind.motorbike),
  ];

  List<Widget> _soat(DriverChangeDraft d) => [
    _tile(d, DocKind.soat),
    const SizedBox(height: 4),
    _soatDate(d),
  ];

  List<Widget> _license(DriverChangeDraft d) => [
    _tile(d, DocKind.license),
    CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      title: const Text('Mi licencia es clase B, categoría II-b'),
      subtitle: _errors['licenseIsB2b'] == null
          ? null
          : Text(
              _errors['licenseIsB2b']!,
              style: const TextStyle(color: AppColors.sos),
            ),
      value: d.licenseIsB2b,
      onChanged: (v) => _edit((d) => d.copyWith(licenseIsB2b: v ?? false)),
    ),
    ExpiryField(
      label: 'Vencimiento de la licencia',
      value: d.licenseExpires,
      error: _errors['licenseExpires'],
      onTap: () => _date(
        d.licenseExpires,
        (v) => _edit((d) => d.copyWith(licenseExpires: v)),
      ),
    ),
  ];

  List<Widget> _helmet(DriverChangeDraft d) => [
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Llevo casco para el pasajero'),
      subtitle: const Text('Los pasajeros lo ven al elegir conductor'),
      value: d.helmet ?? false,
      onChanged: (v) => _edit((d) => d.copyWith(helmet: v)),
    ),
  ];

  List<Widget> _qr(DriverChangeDraft d) => [
    _tile(d, DocKind.paymentQr),
    const SizedBox(height: 8),
    Text(
      'En Yape: Menú › Mi QR › Descargar. En Plin, desde tu banco: Mi QR.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
  ];
}

/// What changed: one tap each.
class _Choices extends StatelessWidget {
  const _Choices({required this.me, required this.onChoose});

  final MyDriver me;
  final ValueChanged<DriverChangeKind> onChoose;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final rejected = me.change?.status == ChangeStatus.rejected
        ? me.change
        : null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text('¿Qué cambió?', style: text.headlineSmall),
        const SizedBox(height: 6),
        Text(
          'Soporte revisa el cambio y te avisa. Mientras tanto sigues '
          'trabajando con tus datos aprobados. Tu nombre y DNI solo los '
          'cambia soporte.',
          style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
        ),
        if (rejected != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.notice,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Soporte no aprobó "${rejected.kind.label}": '
              '${rejected.note ?? 'revisa los datos y envíalo de nuevo'}.',
              style: text.bodyMedium,
            ),
          ),
        ],
        const SizedBox(height: 16),
        for (final kind in DriverChangeKind.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                leading: Icon(kind.icon, color: AppColors.action),
                title: Text(kind.label, style: text.titleMedium),
                subtitle: Text(kind.hint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => onChoose(kind),
              ),
            ),
          ),
      ],
    );
  }
}

/// A change already waits for support: one at a time.
class _Waiting extends StatelessWidget {
  const _Waiting(this.change);

  final DriverChangeRequest change;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.hourglass_top, size: 48, color: AppColors.action),
          const SizedBox(height: 16),
          Text(
            '"${change.kind.label}" está en revisión',
            style: text.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Soporte te avisa cuando lo revise. Mientras tanto sigues '
            'trabajando con tus datos aprobados.',
            style: text.bodyMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
