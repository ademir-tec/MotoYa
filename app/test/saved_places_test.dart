import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motoya/core/local_store.dart';
import 'package:motoya/features/account/emergency_contacts.dart';
import 'package:motoya/features/places/place.dart';
import 'package:motoya/features/places/saved_places.dart';

void main() {
  const plaza = Place('p', 'Plaza Mayor', 'Huamanga', GeoPoint(-13.16, -74.22));

  test('the passenger reads "Casa"; the driver, only the address', () {
    final container = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(MemoryStore())],
    );
    addTearDown(container.dispose);
    final places = container.read(savedPlacesProvider.notifier);

    final home = places.save(
      'Casa',
      const Place(
        'map:1',
        'Jirón Bellido 541',
        'Cercado',
        GeoPoint(-13.16, -74.22),
      ),
    );
    expect(home.isSaved, isTrue);
    expect(home.name, 'Casa');
    expect(home.address, 'Jirón Bellido 541 · Cercado');
    // A place without a street keeps only where it is.
    final aunt = places.save(
      'Tía',
      const Place(
        'map:2',
        'Punto elegido en el mapa',
        'A unos 80 m de Santa Ana',
        GeoPoint(-13.17, -74.23),
      ),
    );
    expect(aunt.address, 'A unos 80 m de Santa Ana');
    // Any other place is already an address.
    expect(plaza.isSaved, isFalse);
    expect(plaza.address, 'Plaza Mayor');
  });

  test('up to five places, each with its own name, kept on the phone', () {
    final store = MemoryStore();
    final container = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    final places = container.read(savedPlacesProvider.notifier);

    final home = places.save('Casa', plaza);
    expect(home.name, 'Casa');
    expect(home.detail, 'Plaza Mayor · Huamanga');
    expect(places.problemWith('casa'), 'Ya tienes un lugar con ese nombre');
    expect(places.problemWith('x'), isNotNull);
    for (final name in ['Trabajo', 'Mamá', 'Universidad', 'Gym']) {
      expect(places.problemWith(name), isNull);
      places.save(name, plaza);
    }
    expect(places.problemWith('Otro'), 'Puedes guardar hasta 5 lugares');

    // Another start of the app reads them back from the phone.
    final again = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(again.dispose);
    expect(again.read(savedPlacesProvider).map((p) => p.name), [
      'Casa',
      'Trabajo',
      'Mamá',
      'Universidad',
      'Gym',
    ]);

    places.remove(home.id);
    expect(container.read(savedPlacesProvider), hasLength(4));
    places.clear();
    expect(store.read('saved_places'), isNull);
  });

  test('emergency contacts survive closing the app', () {
    final store = MemoryStore();
    final container = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    expect(
      container
          .read(emergencyContactsProvider.notifier)
          .add('Mamá', '987654321'),
      isNull,
    );
    final again = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
    addTearDown(again.dispose);
    expect(again.read(emergencyContactsProvider).single.name, 'Mamá');
    again.read(emergencyContactsProvider.notifier).clear();
    expect(store.read('emergency_contacts'), isNull);
  });
}
