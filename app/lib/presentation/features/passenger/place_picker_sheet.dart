import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/application/features/places/current_place.dart';
import 'package:motoya/composition/features/places/geocoding_service.dart';
import 'package:motoya/composition/features/places/location_service.dart';
import 'package:motoya/composition/features/places/place_search_service.dart';
import 'package:motoya/composition/features/places/saved_places.dart';
import 'package:motoya/domain/features/places/current_place.dart';
import 'package:motoya/domain/features/places/location_service.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/domain/features/places/place_search_service.dart';
import 'package:motoya/domain/features/places/saved_places.dart';
import 'package:motoya/presentation/core/theme/app_colors.dart';
import 'package:motoya/presentation/features/places/map_pick_screen.dart';
import 'package:motoya/presentation/features/places/save_place_dialog.dart';

/// Lets the passenger pick their GPS position (pickup only), a point on

/// the map, a known place of Huamanga or any address found while typing

/// (RN-27).

Future<Place?> showPlacePicker(
  BuildContext context, {

  required String title,

  required GeoPoint mapStart,

  required bool forPickup,

  String? excludeId,
}) {
  return showModalBottomSheet<Place>(
    context: context,

    isScrollControlled: true,

    useSafeArea: true,

    backgroundColor: AppColors.surface,

    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),

    builder: (_) => _PlacePicker(
      title: title,

      mapStart: mapStart,

      forPickup: forPickup,

      excludeId: excludeId,
    ),
  );
}

class _PlacePicker extends ConsumerStatefulWidget {
  const _PlacePicker({
    required this.title,

    required this.mapStart,

    required this.forPickup,

    this.excludeId,
  });

  final String title;

  final GeoPoint mapStart;

  final bool forPickup;

  final String? excludeId;

  @override
  ConsumerState<_PlacePicker> createState() => _PlacePickerState();
}

class _PlacePickerState extends ConsumerState<_PlacePicker> {
  String _query = '';

  bool _locating = false;

  /// One search session per opened sheet: Google bills it once.

  final _session = newSearchSession();

  Timer? _searchTimer;

  int _searchId = 0;

  List<PlaceSuggestion> _results = const [];

  bool _searching = false;

  bool _searchFailed = false;

  /// The suggestion being turned into a place.

  String? _resolving;

  String? _resolveError;

  /// Searching starts at this many letters, once typing pauses.

  static const _minQuery = 3;

  @override
  void dispose() {
    _searchTimer?.cancel();

    super.dispose();
  }

  void _onQuery(String value) {
    _searchTimer?.cancel();

    _searchId++;

    final short = value.trim().length < _minQuery;

    setState(() {
      _query = value;

      _resolveError = null;

      if (short) {
        _results = const [];

        _searching = false;

        _searchFailed = false;
      }
    });

    if (short) return;

    _searchTimer = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search() async {
    final id = ++_searchId;

    final query = _query.trim();

    setState(() => _searching = true);

    List<PlaceSuggestion> results;

    var failed = false;

    try {
      results = await ref
          .read(placeSearchServiceProvider)
          .suggest(query, session: _session);
    } on Object {
      results = const [];

      failed = true;
    }

    if (!mounted || id != _searchId) return;

    setState(() {
      _results = results;

      _searching = false;

      _searchFailed = failed;
    });
  }

  Future<void> _choose(PlaceSuggestion suggestion) async {
    if (_resolving != null) return;

    setState(() {
      _resolving = suggestion.id;

      _resolveError = null;
    });

    Place? place;

    String? error;

    try {
      place = await ref
          .read(placeSearchServiceProvider)
          .resolve(suggestion, session: _session);

      if (!inServiceArea(place.point)) {
        error = outsideServiceArea;

        place = null;
      } else if (place.id == widget.excludeId) {
        error = 'Ya elegiste ese lugar como el otro punto';

        place = null;
      }
    } on Object {
      error = 'No pudimos abrir ese lugar. Prueba otra vez.';
    }

    if (!mounted) return;

    if (place != null) {
      Navigator.of(context).pop(place);

      return;
    }

    setState(() {
      _resolving = null;

      _resolveError = error;
    });
  }

  String? _gpsError;

  LocationProblem? _gpsProblem;

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;

      _gpsError = null;

      _gpsProblem = null;
    });

    final location = ref.read(locationServiceProvider);

    CurrentPlace found;

    try {
      found = await locateCurrentPlace(
        location,

        ref.read(geocodingServiceProvider),
      );
    } on Exception {
      found = (
        place: null,

        point: null,

        error: 'No pudimos obtener tu ubicación',

        problem: null,
      );
    }

    if (!mounted) return;

    final place = found.place;

    if (place != null) {
      Navigator.of(context).pop(place);

      return;
    }

    setState(() {
      _locating = false;

      _gpsError = found.error;

      _gpsProblem = found.problem;
    });
  }

  String _normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[áä]'), 'a')
      .replaceAll(RegExp('[éë]'), 'e')
      .replaceAll(RegExp('[íï]'), 'i')
      .replaceAll(RegExp('[óö]'), 'o')
      .replaceAll(RegExp('[úü]'), 'u');

  Future<void> _pickOnMap() async {
    final navigator = Navigator.of(context);

    final place = await navigator.push<Place>(
      MaterialPageRoute(
        builder: (_) =>
            MapPickScreen(start: widget.mapStart, forPickup: widget.forPickup),
      ),
    );

    // With a place, it becomes the pickup or destination; without one (the

    // back arrow), the passenger goes straight back to the home screen.

    if (mounted) navigator.pop(place);
  }

  /// "Guardar un lugar": mark it on the map, name it, and it is chosen.

  Future<void> _saveNew() async {
    final navigator = Navigator.of(context);

    final place = await navigator.push<Place>(
      MaterialPageRoute(
        builder: (_) =>
            MapPickScreen(start: widget.mapStart, forPickup: widget.forPickup),
      ),
    );

    if (place == null || !mounted) return;

    final name = await askSavedPlaceName(context, ref);

    if (name == null || !mounted) return;

    navigator.pop(ref.read(savedPlacesProvider.notifier).save(name, place));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final q = _normalize(_query.trim());

    final saved = ref
        .watch(savedPlacesProvider)
        .where(
          (p) => q.isEmpty || _normalize('${p.name} ${p.detail}').contains(q),
        )
        .toList();

    final canSave =
        q.isEmpty && ref.watch(savedPlacesProvider).length < maxSavedPlaces;

    final places = huamangaPlaces
        .where((p) => p.id != widget.excludeId)
        .where(
          (p) => q.isEmpty || _normalize('${p.name} ${p.detail}').contains(q),
        )
        .toList();

    return DraggableScrollableSheet(
      expand: false,

      initialChildSize: 0.85,

      minChildSize: 0.5,

      builder: (context, scroll) => Column(
        children: [
          const SizedBox(height: 10),

          Container(
            width: 40,

            height: 4,

            decoration: BoxDecoration(
              color: AppColors.border,

              borderRadius: BorderRadius.circular(2),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),

            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,

              children: [
                Text(widget.title, style: text.headlineSmall),

                const SizedBox(height: 12),

                // No autofocus: the keyboard would cover "Usar mi ubicación"

                // and "Elegir en el mapa".
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Buscar una dirección o un lugar',

                    prefixIcon: const Icon(Icons.search),

                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(14),

                            child: SizedBox(
                              width: 18,

                              height: 18,

                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : null,
                  ),

                  textInputAction: TextInputAction.search,

                  onChanged: _onQuery,
                ),

                const SizedBox(height: 8),

                if (widget.forPickup)
                  _MyLocationTile(
                    locating: _locating,

                    error: _gpsError,

                    onTap: _locating ? null : _useMyLocation,

                    onOpenSettings:
                        _gpsProblem == null ||
                            _gpsProblem == LocationProblem.denied
                        ? null
                        : () => ref
                              .read(locationServiceProvider)
                              .openSettings(_gpsProblem!),
                  ),

                ListTile(
                  contentPadding: EdgeInsets.zero,

                  minVerticalPadding: 12,

                  leading: Container(
                    width: 40,

                    height: 40,

                    decoration: BoxDecoration(
                      color: AppColors.actionSoft,

                      borderRadius: BorderRadius.circular(12),
                    ),

                    child: const Icon(
                      Icons.map_outlined,

                      color: AppColors.action,
                    ),
                  ),

                  title: Text(
                    'Elegir en el mapa',

                    style: text.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,

                      color: AppColors.action,
                    ),
                  ),

                  subtitle: Text(
                    'Mueve el pin hasta la puerta exacta',

                    style: text.bodySmall,
                  ),

                  trailing: const Icon(Icons.chevron_right),

                  onTap: _pickOnMap,
                ),

                const Divider(height: 8),
              ],
            ),
          ),

          Expanded(
            child: _Results(
              scroll: scroll,

              saved: saved,

              onSaveNew: canSave ? _saveNew : null,

              places: places,

              results: _results,

              searching: _searching,

              searchFailed: _searchFailed,

              typedEnough: _query.trim().length >= _minQuery,

              resolving: _resolving,

              error: _resolveError,

              onPlace: (p) => Navigator.of(context).pop(p),

              onSuggestion: _choose,
            ),
          ),
        ],
      ),
    );
  }
}

class _MyLocationTile extends StatelessWidget {
  const _MyLocationTile({
    required this.locating,

    required this.error,

    required this.onTap,

    required this.onOpenSettings,
  });

  final bool locating;

  final String? error;

  final VoidCallback? onTap;

  /// Only when the fix is in the phone's settings, not in a new request.

  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final error = this.error;

    return ListTile(
      contentPadding: EdgeInsets.zero,

      minVerticalPadding: 12,

      leading: Container(
        width: 40,

        height: 40,

        decoration: BoxDecoration(
          color: AppColors.positiveSoft,

          borderRadius: BorderRadius.circular(12),
        ),

        child: locating
            ? const Padding(
                padding: EdgeInsets.all(10),

                child: CircularProgressIndicator(
                  strokeWidth: 2.5,

                  color: AppColors.positive,
                ),
              )
            : const Icon(Icons.my_location, color: AppColors.positive),
      ),

      title: Text(
        'Usar mi ubicación',

        style: text.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,

          color: AppColors.positive,
        ),
      ),

      subtitle: error == null
          ? Text(
              locating ? 'Buscando tu ubicación…' : 'Con el GPS de tu celular',

              style: text.bodySmall,
            )
          : Text(error, style: text.bodySmall?.copyWith(color: AppColors.sos)),

      trailing: onOpenSettings == null
          ? null
          : TextButton(onPressed: onOpenSettings, child: const Text('Ajustes')),

      onTap: onTap,
    );
  }
}

/// Known places first, then the addresses found while typing.

class _Results extends StatelessWidget {
  const _Results({
    required this.scroll,

    required this.places,

    required this.results,

    required this.searching,

    required this.searchFailed,

    required this.typedEnough,

    required this.resolving,

    required this.error,

    required this.onPlace,

    required this.onSuggestion,

    this.saved = const [],

    this.onSaveNew,
  });

  final ScrollController scroll;

  /// The passenger's own places, and "Guardar un lugar" while below five.

  final List<Place> saved;

  final VoidCallback? onSaveNew;

  final List<Place> places;

  final List<PlaceSuggestion> results;

  final bool searching;

  final bool searchFailed;

  final bool typedEnough;

  final String? resolving;

  final String? error;

  final ValueChanged<Place> onPlace;

  final ValueChanged<PlaceSuggestion> onSuggestion;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    final error = this.error;

    Widget header(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),

      child: Text(
        label,

        style: text.labelMedium?.copyWith(
          color: AppColors.textMuted,

          letterSpacing: 0.5,
        ),
      ),
    );

    Widget tile({
      required IconData icon,

      required String title,

      required String detail,

      required VoidCallback onTap,

      bool busy = false,
    }) => ListTile(
      minVerticalPadding: 12,

      contentPadding: const EdgeInsets.symmetric(horizontal: 20),

      leading: Container(
        width: 40,

        height: 40,

        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,

          borderRadius: BorderRadius.circular(12),
        ),

        child: busy
            ? const Padding(
                padding: EdgeInsets.all(10),

                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Icon(icon, color: AppColors.action),
      ),

      title: Text(
        title,

        style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),

      subtitle: Text(detail, style: text.bodySmall),

      onTap: onTap,
    );

    final nothing = places.isEmpty && results.isEmpty && !searching;

    return ListView(
      controller: scroll,

      padding: const EdgeInsets.only(bottom: 24),

      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),

            child: Text(
              error,

              style: text.bodyMedium?.copyWith(color: AppColors.sos),
            ),
          ),

        if (saved.isNotEmpty || onSaveNew != null) ...[
          header('MIS LUGARES'),

          for (final p in saved)
            tile(
              icon: savedPlaceIcon(p.name),

              title: p.name,

              detail: p.detail,

              onTap: () => onPlace(p),
            ),

          if (onSaveNew case final onSaveNew?)
            tile(
              icon: Icons.bookmark_add_outlined,

              title: 'Guardar un lugar',

              detail: saved.isEmpty
                  ? 'Tu casa, tu trabajo… hasta $maxSavedPlaces lugares'
                  : 'Puedes guardar hasta $maxSavedPlaces lugares',

              onTap: onSaveNew,
            ),
        ],

        if (places.isNotEmpty) ...[
          header('LUGARES CONOCIDOS'),

          for (final p in places)
            tile(
              icon: Icons.place_outlined,

              title: p.name,

              detail: p.detail,

              onTap: () => onPlace(p),
            ),
        ],

        if (results.isNotEmpty) ...[
          header('DIRECCIONES'),

          for (final r in results)
            tile(
              icon: Icons.location_on_outlined,

              title: r.title,

              detail: r.detail,

              busy: resolving == r.id,

              onTap: () => onSuggestion(r),
            ),
        ],

        if (searchFailed && results.isEmpty && places.isEmpty)
          _Hint('No pudimos buscar direcciones ahora. Usa "Elegir en el mapa".')
        else if (nothing && (typedEnough || places.isEmpty))
          _Hint(
            typedEnough
                ? 'No encontramos esa dirección. Usa "Elegir en el mapa" '
                      'para marcarla.'
                : 'Escribe al menos 3 letras para buscar direcciones.',
          ),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),

    child: Text(
      text,

      textAlign: TextAlign.center,

      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: AppColors.textMuted),
    ),
  );
}
