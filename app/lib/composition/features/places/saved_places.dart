import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:motoya/domain/features/places/place.dart';
import 'package:motoya/presentation/features/places/saved_places.dart';

final savedPlacesProvider =
    NotifierProvider<SavedPlacesController, List<Place>>(
      SavedPlacesController.new,
    );
