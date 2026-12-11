enum ModuleCasesScreenKind { sos, complaint }

String moduleCasesScreenCollection(String kind) =>
    kind == 'sos' ? 'sosAlerts' : 'complaints';

String moduleCasesScreenTitle(String kind, Map<String, dynamic> c) =>
    kind == 'sos'
    ? 'SOS de ${c['byName'] ?? 'un usuario'} '
          '(${c['by'] == 'driver' ? 'conductor' : 'pasajero'})'
    : '${c['category'] ?? 'Reclamo'} · ${c['authorName'] ?? ''}';

String moduleCasesScreenSummary(String kind, Map<String, dynamic> c) =>
    kind == 'sos'
    ? 'Viaje ${c['tripId'] ?? '—'} · ${c['driverName'] ?? ''}'
          '${c['plate'] == null ? '' : ' (${c['plate']})'}'
    : c['text'] as String? ?? '';
