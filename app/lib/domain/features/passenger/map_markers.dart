import 'package:motoya/domain/features/places/place.dart';

/// Marker images in assets/markers, made from the owner's icons. Each map

/// image has its point (the tip of the pin, the middle of the motorbike)

/// at the center, so every map anchors them the same way.

enum MapMarker {
  /// A nearby free motorbike: the red motorbike seen from above, drawn

  /// semi-transparent. It turns with the way the driver goes.

  nearby('assets/markers/moto.png', 34),

  /// The driver of the trip, the same motorbike a little bigger and solid.

  driver('assets/markers/moto.png', 38),

  /// The pickup point: an orange pin with a white border.

  pickup('assets/markers/pin.png', 50),

  /// The destination: the same orange pin.

  destination('assets/markers/pin.png', 50),

  /// The trip's motorbike once the passenger is on board: an orange

  /// helmet with a white border (the owner, 29 Sep 2026). Drawn from the

  /// Material "sports_motorsports" icon (Apache 2.0). It does not turn.

  onBoard('assets/markers/helmet.png', 48);

  const MapMarker(this.asset, this.size);

  final String asset;

  /// Width on screen, in logical pixels, of the whole image.

  final double size;

  /// How opaque nearby motorbikes look, so they read as "available".

  static const nearbyOpacity = 0.75;
}

/// Small version of the pin for lists and rows.

const pinIconAsset = 'assets/markers/pin_icon.png';

/// A motorbike on the map and where its front points (degrees, 0 north).

class MapMotorbike {
  const MapMotorbike(this.at, {this.heading = 0});

  final GeoPoint at;

  final double heading;

  @override
  bool operator ==(Object other) =>
      other is MapMotorbike && other.at == at && other.heading == heading;

  @override
  int get hashCode => Object.hash(at, heading);
}

/// Follows a moving point and says where it is heading. It only turns

/// after moving a few metres: GPS noise while the driver waits must not

/// spin the motorbike, which keeps facing the way it came along the street.

class HeadingTracker {
  HeadingTracker([this.heading = 0]);

  /// Metres the point has to move before the heading changes.

  static const minMoveMeters = 5.0;

  double heading;

  GeoPoint? _from;

  /// Whether the point has moved enough to know its heading.

  bool get known => _known;

  bool _known = false;

  double update(GeoPoint to) {
    final from = _from;

    if (from == null) {
      _from = to;
    } else if (from.distanceKmTo(to) * 1000 >= minMoveMeters) {
      heading = from.headingTo(to);

      _known = true;

      _from = to;
    }

    return heading;
  }
}
