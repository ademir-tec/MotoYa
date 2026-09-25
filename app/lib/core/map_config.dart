/// Map provider settings, read at build time from
/// `--dart-define-from-file=secrets.json` (copy secrets.example.json).
/// Nothing here is in Git.
library;

/// Google Maps Platform key. Empty means the free providers: MapLibre with
/// OpenFreeMap tiles, OSRM or GraphHopper for routes and Photon for
/// addresses.
const googleMapsApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');

const useGoogleMaps = googleMapsApiKey != '';

/// Google's motorcycle routes are billed as Enterprise; car routes respect
/// the same one-way streets and cost less, so they are the default.
const googleTwoWheelerRoutes = bool.fromEnvironment(
  'GOOGLE_ROUTES_TWO_WHEELER',
);

/// SHA-1 of the app's signing certificate, only when the key is restricted
/// to the Android app (Routes API checks it with [androidPackage]).
const googleAndroidCertSha1 = String.fromEnvironment(
  'GOOGLE_ANDROID_CERT_SHA1',
);

const androidPackage = 'pe.motoya.motoya';
