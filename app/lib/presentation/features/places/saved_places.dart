import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/composition/core/local_store.dart';
import 'package:motoya/domain/features/places/geocoding_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/saved_places.dart';

/// The passenger's own places ("Casa", "Trabajo", "Mamá"…), one tap away

/// in "¿A dónde vas?". Kept only on this phone: they cost nothing on the

/// server and a home address never leaves the phone. Signing out erases

/// them.

class SavedPlacesController extends Notifier<List<Place>> {
  static const _key = 'saved_places';

  @override
  List<Place> build() {
    final raw = ref.watch(localStoreProvider).read(_key);

    if (raw == null) return const [];

    try {
      return [
        for (final p in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
          Place(
            p['id'] as String,

            p['name'] as String,

            p['detail'] as String? ?? '',

            GeoPoint(
              (p['lat'] as num).toDouble(),

              (p['lng'] as num).toDouble(),
            ),
          ),
      ];
    } on Object {
      return const [];
    }
  }

  /// Why [name] cannot be used for a new place, or null when it can.

  String? problemWith(String name, {String? replacing}) {
    final clean = name.trim();

    if (clean.length < 2 || clean.length > 20) {
      return 'Escribe un nombre de 2 a 20 letras';
    }

    final taken = state.any(
      (p) => p.id != replacing && p.name.toLowerCase() == clean.toLowerCase(),
    );

    if (taken) return 'Ya tienes un lugar con ese nombre';

    if (replacing == null && state.length >= maxSavedPlaces) {
      return 'Puedes guardar hasta $maxSavedPlaces lugares';
    }

    return null;
  }

  /// Saves [place] under [name]; its address shows below the name and is

  /// what the driver reads.

  Place save(String name, Place place) {
    final detail = [
      if (place.name != unnamedPointTitle) place.name,

      place.detail,
    ].where((s) => s.isNotEmpty).join(' · ');

    // Unique even when two are saved within the same clock tick.

    var stamp = DateTime.now().microsecondsSinceEpoch;

    while (state.any((p) => p.id == '$savedPlaceIdPrefix$stamp')) {
      stamp++;
    }

    final saved = Place(
      '$savedPlaceIdPrefix$stamp',

      name.trim(),

      detail,

      place.point,
    );

    state = [...state, saved];

    _write();

    return saved;
  }

  void rename(String id, String name) {
    state = [
      for (final p in state)
        p.id == id ? Place(p.id, name.trim(), p.detail, p.point) : p,
    ];

    _write();
  }

  void remove(String id) {
    state = [
      for (final p in state)
        if (p.id != id) p,
    ];

    _write();
  }

  void _write() {
    final store = ref.read(localStoreProvider);

    if (state.isEmpty) {
      store.remove(_key);

      return;
    }

    store.write(
      _key,

      jsonEncode([
        for (final p in state)
          {
            'id': p.id,

            'name': p.name,

            'detail': p.detail,

            'lat': p.point.lat,

            'lng': p.point.lng,
          },
      ]),
    );
  }

  /// Signing out forgets them on this phone.

  void clear() {
    state = const [];

    ref.read(localStoreProvider).remove(_key);
  }
}
