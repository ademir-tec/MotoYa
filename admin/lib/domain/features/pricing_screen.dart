// One value the owner can change (RF-S09, RF-S12).

class _Field {
  const _Field(this.key, this.label, this.unit, this.fallback, this.hint);

  final String key;

  final String label;

  final String unit;

  final double fallback;

  final String hint;
}

const modulePricingScreenGroups = {
  'Tarifa': [
    _Field(
      'pricePerKm',

      'Precio por km',

      'S/',

      2.14,

      'Tarifa recomendada = km × este precio (RN-01)',
    ),

    _Field(
      'minFare',

      'Tarifa mínima',

      'S/',

      3,

      'Ningún viaje baja de aquí (RN-04)',
    ),

    _Field(
      'nightSurcharge',

      'Recargo nocturno',

      'S/',

      2,

      'De 11:00 p. m. a 4:30 a. m. (RN-60)',
    ),
  ],

  'Comisión y saldo': [
    _Field(
      'commissionPerKm',

      'Comisión por km',

      'S/',

      0.333,

      'Lo que MotoYa cobra al conductor (RN-11)',
    ),

    _Field('minTopUp', 'Recarga mínima', 'S/', 10, 'RN-15'),
  ],

  'Espera': [
    _Field(
      'freeWaitMinutes',

      'Espera gratis',

      'min',

      5,

      'Desde que el conductor marca "Llegué" (RN-32)',
    ),

    _Field(
      'waitPerMinute',

      'Recargo por minuto',

      'S/',

      0.5,

      'Después de la espera gratis (RN-33)',
    ),

    _Field('noShowAfterMinutes', '"No se presentó" desde', 'min', 3, 'RN-35'),

    _Field(
      'noShowMeters',

      'Distancia para "No se presentó"',

      'm',

      30,

      'El conductor debe estar a esta distancia o menos (RN-35)',
    ),
  ],
};
