import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/format.dart';
import '../../../shared/photo_picker.dart';
import 'driver_application.dart';

/// CU-09: the driver's registration in five steps (RF-C01 to RF-C03).
/// Each step checks its own fields before moving on.
class DriverRegistrationScreen extends ConsumerStatefulWidget {
  const DriverRegistrationScreen({super.key});

  @override
  ConsumerState<DriverRegistrationScreen> createState() =>
      _DriverRegistrationScreenState();
}

class _DriverRegistrationScreenState
    extends ConsumerState<DriverRegistrationScreen> {
  var _step = RegistrationStep.personal;
  Map<String, String> _errors = const {};
  var _sending = false;
  final _scroll = ScrollController();

  late final DriverApplication _start = ref.read(driverApplicationProvider);
  late final _fullName = TextEditingController(text: _start.fullName);
  late final _dni = TextEditingController(text: _start.dni);
  late final _brand = TextEditingController(text: _start.brand);
  late final _model = TextEditingController(text: _start.model);
  late final _color = TextEditingController(text: _start.color);
  late final _plate = TextEditingController(text: _start.plate);
  late final _year = TextEditingController(text: _start.year?.toString());

  @override
  void dispose() {
    for (final c in [_fullName, _dni, _brand, _model, _color, _plate, _year]) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  DriverApplicationController get _draft =>
      ref.read(driverApplicationProvider.notifier);

  void _edit(DriverApplication Function(DriverApplication) change) {
    _draft.update(change);
    if (_errors.isNotEmpty) setState(() => _errors = const {});
  }

  Future<void> _photo(DocKind kind) async {
    final bytes = await pickPhoto(
      context,
      ref,
      cameraOnly: kind == DocKind.selfie,
    );
    if (bytes == null) return;
    _draft.setPhoto(kind, bytes);
    if (_errors.containsKey(kind.name)) {
      setState(() => _errors = {..._errors}..remove(kind.name));
    }
  }

  Future<void> _date(DateTime? current, void Function(DateTime) set) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 12),
      helpText: 'Fecha de vencimiento',
    );
    if (picked != null) set(picked);
  }

  void _back() {
    if (_step.index == 0) {
      context.canPop() ? context.pop() : context.go('/conductor/registro');
      return;
    }
    setState(() {
      _step = RegistrationStep.values[_step.index - 1];
      _errors = const {};
    });
    _scroll.jumpTo(0);
  }

  Future<void> _next() async {
    final errors = validateStep(
      _step,
      ref.read(driverApplicationProvider),
      DateTime.now(),
    );
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;
    if (_step != RegistrationStep.review) {
      setState(() => _step = RegistrationStep.values[_step.index + 1]);
      _scroll.jumpTo(0);
      return;
    }
    setState(() => _sending = true);
    await ref
        .read(driverRegistrationServiceProvider)
        .submit(ref.read(driverApplicationProvider));
    if (!mounted) return;
    context.go('/conductor/registro/estado');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final a = ref.watch(driverApplicationProvider);
    final last = _step == RegistrationStep.review;

    return PopScope(
      canPop: _step.index == 0,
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
          title: const Text('Registro de conductor'),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Paso ${_step.index + 1} de '
                    '${RegistrationStep.values.length}',
                    style: text.labelLarge?.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (_step.index + 1) / RegistrationStep.values.length,
                      minHeight: 6,
                      color: AppColors.action,
                      backgroundColor: AppColors.surfaceAlt,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Text(_step.title, style: text.headlineSmall),
                  const SizedBox(height: 12),
                  ...switch (_step) {
                    RegistrationStep.personal => _personal(a),
                    RegistrationStep.motorbike => _motorbike(a),
                    RegistrationStep.documents => _documents(a),
                    RegistrationStep.payment => _payment(a),
                    RegistrationStep.review => _review(a),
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
                          'Revisa lo marcado en rojo',
                          textAlign: TextAlign.center,
                          style: text.bodyMedium?.copyWith(
                            color: AppColors.sos,
                          ),
                        ),
                      ),
                    FilledButton(
                      onPressed: _sending ? null : _next,
                      child: _sending
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(last ? 'Enviar a revisión' : 'Siguiente'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _personal(DriverApplication a) => [
    _Intro(
      'Escribe tus datos tal como figuran en tu DNI. El pasajero verá tu '
      'nombre y tu selfie.',
    ),
    TextField(
      controller: _fullName,
      textCapitalization: TextCapitalization.words,
      decoration: InputDecoration(
        labelText: 'Nombres y apellidos',
        errorText: _errors['fullName'],
      ),
      onChanged: (v) => _edit((a) => a.copyWith(fullName: v)),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _dni,
      keyboardType: TextInputType.number,
      maxLength: 8,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: 'DNI',
        counterText: '',
        errorText: _errors['dni'],
      ),
      onChanged: (v) => _edit((a) => a.copyWith(dni: v)),
    ),
    const SizedBox(height: 16),
    _PhotoTile(
      kind: DocKind.selfie,
      bytes: a.photos[DocKind.selfie],
      error: _errors[DocKind.selfie.name],
      onTap: () => _photo(DocKind.selfie),
    ),
  ];

  List<Widget> _motorbike(DriverApplication a) => [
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
            onChanged: (v) => _edit((a) => a.copyWith(brand: v)),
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
            onChanged: (v) => _edit((a) => a.copyWith(model: v)),
          ),
        ),
      ],
    ),
    const SizedBox(height: 12),
    Row(
      children: [
        Expanded(
          child: TextField(
            controller: _color,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Color',
              hintText: 'Rojo',
              errorText: _errors['color'],
            ),
            onChanged: (v) => _edit((a) => a.copyWith(color: v)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _year,
            keyboardType: TextInputType.number,
            maxLength: 4,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Año',
              hintText: '2022',
              counterText: '',
              errorText: _errors['year'],
            ),
            onChanged: (v) => _edit(
              (a) => int.tryParse(v) == null
                  ? a.copyWith(clearYear: true)
                  : a.copyWith(year: int.parse(v)),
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
      onChanged: (v) => _edit((a) => a.copyWith(plate: normalizePlate(v))),
    ),
    const SizedBox(height: 12),
    _PhotoTile(
      kind: DocKind.motorbike,
      bytes: a.photos[DocKind.motorbike],
      error: _errors[DocKind.motorbike.name],
      onTap: () => _photo(DocKind.motorbike),
    ),
    const SizedBox(height: 4),
    SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Llevo casco para el pasajero'),
      subtitle: const Text('Los pasajeros lo ven al elegir conductor'),
      value: a.passengerHelmet,
      onChanged: (v) => _edit((a) => a.copyWith(passengerHelmet: v)),
    ),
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
      value: a.ownsMotorbike,
      onChanged: (v) => _edit((a) => a.copyWith(ownsMotorbike: v ?? false)),
    ),
  ];

  List<Widget> _documents(DriverApplication a) => [
    _Intro(
      'Toma fotos nítidas, sin reflejos y con todo el documento a la vista. '
      'Solo soporte las ve.',
    ),
    for (final kind in [DocKind.dniFront, DocKind.dniBack])
      _PhotoTile(
        kind: kind,
        bytes: a.photos[kind],
        error: _errors[kind.name],
        onTap: () => _photo(kind),
      ),
    const SizedBox(height: 8),
    _PhotoTile(
      kind: DocKind.license,
      bytes: a.photos[DocKind.license],
      error: _errors[DocKind.license.name],
      onTap: () => _photo(DocKind.license),
    ),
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
      value: a.licenseIsB2b,
      onChanged: (v) => _edit((a) => a.copyWith(licenseIsB2b: v ?? false)),
    ),
    _DateField(
      label: 'Vencimiento de la licencia',
      value: a.licenseExpires,
      error: _errors['licenseExpires'],
      onTap: () => _date(
        a.licenseExpires,
        (d) => _edit((a) => a.copyWith(licenseExpires: d)),
      ),
    ),
    const SizedBox(height: 12),
    _PhotoTile(
      kind: DocKind.soat,
      bytes: a.photos[DocKind.soat],
      error: _errors[DocKind.soat.name],
      onTap: () => _photo(DocKind.soat),
    ),
    _DateField(
      label: 'Vencimiento del SOAT',
      value: a.soatExpires,
      error: _errors['soatExpires'],
      onTap: () =>
          _date(a.soatExpires, (d) => _edit((a) => a.copyWith(soatExpires: d))),
    ),
    const SizedBox(height: 12),
    for (final kind in [DocKind.tiv, DocKind.record])
      _PhotoTile(
        kind: kind,
        bytes: a.photos[kind],
        error: _errors[kind.name],
        onTap: () => _photo(kind),
      ),
  ];

  List<Widget> _payment(DriverApplication a) => [
    _Intro(
      'Opcional: si aceptas pagos por Yape o Plin, sube tu QR y el pasajero '
      'lo verá al pagar el viaje. Puedes agregarlo después.',
    ),
    _PhotoTile(
      kind: DocKind.paymentQr,
      bytes: a.photos[DocKind.paymentQr],
      error: _errors[DocKind.paymentQr.name],
      onTap: () => _photo(DocKind.paymentQr),
    ),
    const SizedBox(height: 8),
    _Note('En Yape: Menú › Mi QR › Descargar. En Plin, desde tu banco: Mi QR.'),
  ];

  List<Widget> _review(DriverApplication a) {
    final text = Theme.of(context).textTheme;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: text.bodyMedium?.copyWith(color: AppColors.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    final photos = DocKind.values.where(a.photos.containsKey).length;
    return [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            row('Nombre', a.fullName.trim()),
            row('DNI', a.dni),
            row('Moto', '${a.brand.trim()} ${a.model.trim()} · ${a.year}'),
            row('Color y placa', '${a.color.trim()} · ${a.plate}'),
            row('Casco pasajero', a.passengerHelmet ? 'Sí' : 'No'),
            row(
              'Licencia',
              'B-IIb, vence ${a.licenseExpires == null ? '—' : formatDate(a.licenseExpires!)}',
            ),
            row(
              'SOAT',
              'Vence ${a.soatExpires == null ? '—' : formatDate(a.soatExpires!)}',
            ),
            row('Fotos', '$photos de ${DocKind.values.length}'),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _Note(
        'Soporte revisa tu registro de 8:00 a 20:00 y te avisa. Si algo no '
        'se ve bien, te pedirá corregirlo sin empezar de nuevo.',
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        title: const Text(
          'Acepto los términos de uso y autorizo el uso de mis datos según '
          'la política de privacidad (Ley N.º 29733)',
        ),
        subtitle: _errors['acceptedTerms'] == null
            ? null
            : Text(
                _errors['acceptedTerms']!,
                style: const TextStyle(color: AppColors.sos),
              ),
        value: a.acceptedTerms,
        onChanged: (v) => _edit((a) => a.copyWith(acceptedTerms: v ?? false)),
      ),
    ];
  }
}

class _Intro extends StatelessWidget {
  const _Intro(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyLarge
          ?.copyWith(color: AppColors.textMuted),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.surfaceAlt,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text, style: Theme.of(context).textTheme.bodySmall),
  );
}

/// One photo to take: a thumbnail once taken, with a hint before.
class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.kind,
    required this.bytes,
    required this.onTap,
    this.error,
  });

  final DocKind kind;
  final Uint8List? bytes;
  final VoidCallback onTap;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bytes = this.bytes;
    final error = this.error;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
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
                color: error != null
                    ? AppColors.sos
                    : bytes != null
                    ? AppColors.positive
                    : AppColors.border,
                width: error != null || bytes != null ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 52,
                    height: 52,
                    color: AppColors.surfaceAlt,
                    child: bytes == null
                        ? Icon(
                            kind == DocKind.selfie
                                ? Icons.face_outlined
                                : Icons.add_a_photo_outlined,
                            color: AppColors.action,
                          )
                        : Image.memory(bytes, fit: BoxFit.cover),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(kind.label, style: text.titleSmall),
                      Text(
                        error ??
                            (bytes == null ? kind.hint : 'Toca para cambiarla'),
                        style: text.bodySmall?.copyWith(
                          color: error != null ? AppColors.sos : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  bytes == null ? Icons.chevron_right : Icons.check_circle,
                  color: bytes == null
                      ? AppColors.textMuted
                      : AppColors.positive,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
    this.error,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final value = this.value;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          suffixIcon: const Icon(Icons.calendar_today_outlined),
        ),
        child: Text(value == null ? 'Elegir fecha' : formatDate(value)),
      ),
    );
  }
}
